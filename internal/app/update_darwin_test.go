package app

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/fsevents"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestIncrementalScanMapsDataVolumeEventsIntoShortSystemRoot(t *testing.T) {
	a, fixture := testApp(t)
	resolved, err := filepath.EvalSymlinks(fixture)
	if err != nil {
		t.Fatal(err)
	}
	display := a.Links.Display(resolved)
	root := strings.TrimPrefix(display, "/private")
	physical := a.Links.Real(display)
	if root == display || physical == display {
		t.Skip("fixture needs both the short system alias and the APFS data-volume spelling")
	}
	for _, path := range []string{root, physical} {
		original, err := os.Stat(fixture)
		alias, aliasErr := os.Stat(path)
		if err != nil || aliasErr != nil || !os.SameFile(original, alias) {
			t.Fatalf("fixture alias %s does not name source %s: %v %v", path, fixture, aliasErr, err)
		}
	}
	ctx := context.Background()
	before, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if before.Tree.RootPath() != root || before.Meta.EventID == 0 || before.Meta.FSEvents == "" {
		t.Fatalf("fixture did not record a short-path journal baseline: %+v", before.Meta)
	}
	set := newChanges(a.pathMapper(before.Tree.RootPath()), a.statePath(""))
	set.good = before.Meta.EventID
	write(t, filepath.Join(root, "docs", "new.bin"), 3<<20)
	stream := &fakeStreams{scripts: []func(func([]fsevents.Event)) error{
		func(deliver func([]fsevents.Event)) error {
			deliver([]fsevents.Event{
				{Path: filepath.Join(physical, "docs"), ID: before.Meta.EventID + 1},
				{Flags: fsevents.HistoryDone, ID: before.Meta.EventID + 2},
			})
			return nil
		},
	}}
	w := startWatcher(ctx, before.Tree.RootPath(), before.Meta.EventID, set, nil, stream.watch)
	a.watch = w
	t.Cleanup(func() { w.stop(); <-w.ended })

	updated, err := a.Scan(ctx, ScanOptions{Root: root}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if !updated.Meta.Incremental || updated.Meta.Changed != 1 || updated.Meta.Files != before.Meta.Files+1 {
		t.Fatalf("acknowledged event did not reach the recorded tree: before=%+v after=%+v", before.Meta, updated.Meta)
	}
	full, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	assertMatchingScanTrees(t, updated.Tree, full.Tree)
}

func TestJournalPathMapperPreservesTreeSpellingAndFolderBoundary(t *testing.T) {
	a, _ := testApp(t)
	for _, test := range []struct {
		root, event, want string
	}{
		{dataVolume, "/private/var/log", dataVolume + "/private/var/log"},
		{"/tmp/example", "/System/Volumes/Data/private/tmp/example/sub", "/tmp/example/sub"},
		{"/System/Volumes/Data/private/tmp/example", "/tmp/example/sub", "/System/Volumes/Data/private/tmp/example/sub"},
		{"/tmp/example", "/private/tmp/example", "/tmp/example"},
		{"/tmp/example", "/private/tmp/examples/sub", ""},
		{"/tmp/example", "/private/tmp/example-other/sub", ""},
	} {
		got, found := a.pathMapper(test.root)(test.event)
		if got != test.want || found != (test.want != "") {
			t.Errorf("root %q event %q mapped to %q, %t; want %q", test.root, test.event, got, found, test.want)
		}
	}
}

func TestVirtualFilesystemRootDoesNotUseOneVolumeJournal(t *testing.T) {
	a, _ := testApp(t)
	r := &ScanResult{Tree: tree.New("/")}
	r.Meta.EventID, r.Meta.FSEvents = 1, "fixture"
	why := ""
	a.SetChangesUnknownHandler(func(reason string) { why = reason })
	if _, _, ok := a.changesSince(context.Background(), r, false, nil); ok || !strings.Contains(why, "more than one volume") {
		t.Fatalf("virtual root needs a full scan, got %q (incremental %t)", why, ok)
	}
}

func TestNativeJournalUpdateMatchesFullScan(t *testing.T) {
	a, root := testApp(t)
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	first, err := a.Scan(ctx, ScanOptions{Root: root}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if first.Meta.EventID == 0 || first.Meta.FSEvents == "" || first.Meta.Incremental {
		t.Fatalf("a first scan is full and records where it stands: %+v", first.Meta)
	}
	write(t, filepath.Join(root, "docs", "b.bin"), 4<<20)
	write(t, filepath.Join(root, "new", "c.bin"), 3<<20)
	if err := os.Remove(filepath.Join(root, "docs", "a.txt")); err != nil {
		t.Fatal(err)
	}
	// This checks real journal replay and incremental correctness, not the
	// interactive latency policy. A sleep before Scan cannot acknowledge a
	// watcher that Scan has not started yet. Use the background scan's delivery
	// boundary, bounded by the test context; missing delivery still fails below.
	// Immediate interactive scans and their safe full-scan fallback are covered
	// separately in scan_freshness_darwin_test.go and changes_test.go.
	again, err := a.Scan(ctx, ScanOptions{Root: root, Gentle: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if !again.Meta.Incremental || again.Meta.Changed == 0 || again.Meta.EventID <= first.Meta.EventID {
		t.Fatalf("scan again should update in place: %+v", again.Meta)
	}
	full, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if full.Meta.Incremental {
		t.Fatal("asked for a full scan")
	}
	got, want := again.Tree.Node(again.Tree.Root()), full.Tree.Node(full.Tree.Root())
	if got.Alloc != want.Alloc || got.Unique != want.Unique || got.Files != want.Files {
		t.Fatalf("updated %+v, full %+v", got, want)
	}
	// Aggregate totals alone could hide a missed path or compensating errors.
	// Compare every reachable node by path, independent of allocation-order IDs.
	nodes := func(tr *tree.Tree) map[string]tree.Node {
		result := make(map[string]tree.Node)
		pending := []tree.ID{tr.Root()}
		for len(pending) > 0 {
			id := pending[len(pending)-1]
			pending = pending[:len(pending)-1]
			node := tr.Node(id)
			node.ID, node.Parent = 0, 0
			result[tr.Path(id)] = node
			pending = append(pending, tr.Children(id)...)
		}
		return result
	}
	updatedNodes, fullNodes := nodes(again.Tree), nodes(full.Tree)
	if len(updatedNodes) != len(fullNodes) {
		t.Fatalf("updated nodes %d, full nodes %d", len(updatedNodes), len(fullNodes))
	}
	for path, want := range fullNodes {
		if got, exists := updatedNodes[path]; !exists || got != want {
			t.Fatalf("node %s: updated %+v (exists %t), full %+v", path, got, exists, want)
		}
	}
	if len(again.Findings) != len(full.Findings) {
		t.Fatalf("findings after update %d, after full scan %d", len(again.Findings), len(full.Findings))
	}
}

func TestFailedUpdateKeepsThePublishedScan(t *testing.T) {
	a, root := testApp(t)
	ctx := context.Background()
	first, err := a.Scan(ctx, ScanOptions{Root: root}, nil)
	if err != nil {
		t.Fatal(err)
	}
	before := first.Tree.Node(first.Tree.Root()).Alloc
	write(t, filepath.Join(root, "new", "c.bin"), 3<<20)
	// This tests rollback/retry after a failed publication. Native journal
	// delivery is allowed to miss the interactive deadline and fall back to a
	// full scan, so use one acknowledged script rather than a guessed sleep.
	recordedRoot := first.Tree.RootPath()
	set := newChanges(a.pathMapper(recordedRoot), a.statePath(""))
	set.good = first.Meta.EventID
	eventRoot, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	stream := &fakeStreams{scripts: []func(func([]fsevents.Event)) error{
		func(deliver func([]fsevents.Event)) error {
			deliver([]fsevents.Event{{Path: eventRoot, ID: first.Meta.EventID + 1}, {Flags: fsevents.HistoryDone, ID: first.Meta.EventID + 2}})
			return nil
		},
	}}
	w := startWatcher(ctx, recordedRoot, first.Meta.EventID, set, nil, stream.watch)
	a.watch = w
	t.Cleanup(func() { w.stop(); <-w.ended })

	snaps := filepath.Join(sys.StateDir(a.Env), "snapshots")
	if err := os.Chmod(snaps, 0o500); err != nil {
		t.Fatal(err)
	}
	_, err = a.Scan(ctx, ScanOptions{Root: root}, nil)
	os.Chmod(snaps, 0o755)
	if err == nil {
		t.Fatal("saving the snapshot should have failed")
	}
	back, err := a.Last()
	if err != nil {
		t.Fatal(err)
	}
	if back != first || back.Tree.Node(back.Tree.Root()).Alloc != before {
		t.Fatal("after a failed update the published snapshot remains unchanged")
	}
	if pending := set.report(); !pending.Ready || pending.Lost || pending.Folders != 1 {
		t.Fatalf("failed update did not return its acknowledged changes: %+v", pending)
	}
	again, err := a.Scan(ctx, ScanOptions{Root: root}, nil)
	if err != nil {
		t.Fatal(err)
	}
	full, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if !again.Meta.Incremental || again.Tree.Node(again.Tree.Root()) != full.Tree.Node(full.Tree.Root()) {
		t.Fatalf("the changes are kept for the next update: %+v vs %+v", again.Tree.Node(again.Tree.Root()), full.Tree.Node(full.Tree.Root()))
	}
	if stream.count(&stream.flushed) != 2 || len(stream.sinces()) != 1 {
		t.Fatal("retry must reuse returned changes without another scripted delivery")
	}
}
