package app

import (
	"context"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/fsevents"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
)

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
	set := newChanges(a.pathMapper(root), a.statePath(""))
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
	w := startWatcher(ctx, root, first.Meta.EventID, set, nil, stream.watch)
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
