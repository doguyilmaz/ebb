package app

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/fsevents"
	"github.com/doguyilmaz/ebb/internal/history"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// A response that already holds the published result must remain a coherent
// snapshot while the next scan is enumerated, analyzed and committed.
func incrementalFixture(t *testing.T) (*App, string, *ScanResult) {
	t.Helper()
	a, home := cleanApp(t)
	previous, err := a.Last()
	if err != nil {
		t.Fatal(err)
	}
	previous.Meta.EventID = 123
	previous.Meta.FSEvents = "fixture-volume"
	mapPath := a.pathMapper(previous.Tree.RootPath())
	ignore, ok := mapPath(a.statePath(""))
	if !ok {
		t.Fatal("fixture state directory is outside its recorded scan")
	}
	set := newChanges(mapPath, ignore)
	folder := filepath.Join(home, "w")
	set.add([]fsevents.Event{{ID: 124, Path: folder, Flags: 0}, {ID: 125, Flags: fsevents.HistoryDone}})
	watcher := &watcher{root: previous.Tree.RootPath(), set: set, flush: make(chan fsevents.FlushRequest), ended: make(chan struct{})}
	a.watch = watcher
	ctx, cancel := context.WithCancel(context.Background())
	t.Cleanup(cancel)
	go func() {
		for {
			select {
			case done := <-watcher.flush:
				done.Done <- true
			case <-ctx.Done():
				return
			}
		}
	}()
	return a, home, previous
}

func TestIncrementalScanDoesNotEditThePublishedSnapshot(t *testing.T) {
	a, home, previous := incrementalFixture(t)
	before := previous.Tree.Node(previous.Tree.Root())
	oldFile := fileNow(a.statePath("last.tree"))
	folder := filepath.Join(home, "w")
	write(t, filepath.Join(folder, "new-folder", "new.bin"), 4<<20)
	observed := false
	result, err := a.Scan(context.Background(), ScanOptions{Root: home}, func(p walk.Progress) {
		if p.Phase != "analyzing" {
			return
		}
		observed = true
		published, e := a.Last()
		if e != nil {
			t.Error(e)
			return
		}
		actual := published.Tree.Node(published.Tree.Root())
		if actual.Alloc != before.Alloc || actual.Files != before.Files {
			t.Errorf("published tree changed before commit: before=%d/%d current=%d/%d", before.Alloc, before.Files, actual.Alloc, actual.Files)
		}
	})
	if err != nil {
		t.Fatal(err)
	}
	if !observed || !result.Meta.Incremental {
		t.Fatal("fixture did not exercise an incremental scan")
	}
	held := previous.Tree.Node(previous.Tree.Root())
	if held.Alloc != before.Alloc || held.Files != before.Files {
		t.Error("existing response still points to a mutated tree")
	}
	if result.Tree.Node(result.Tree.Root()).Alloc <= before.Alloc {
		t.Fatal("new snapshot did not include the new file")
	}
	if result.Meta.Dirs != previous.Meta.Dirs+1 {
		t.Errorf("incremental scan kept old folder count: before=%d after=%d", previous.Meta.Dirs, result.Meta.Dirs)
	}
	if newFile := fileNow(a.statePath("last.tree")); newFile == nil || sameSave(oldFile, newFile) {
		t.Fatal("a changed scan must publish a new tree")
	}
}

func TestIncrementalOnlineOnlyCoverageRequiresAnUnchangedInventory(t *testing.T) {
	for _, name := range []string{"journal-only", "folders relisted"} {
		t.Run(name, func(t *testing.T) {
			a, home, previous := incrementalFixture(t)
			observed := history.ScanOnlineOnly{Files: 12, Folders: 1}
			previous.Meta.OnlineOnly = &observed
			unchanged := name == "journal-only"
			if unchanged {
				a.watch.set.takeSettled()
			}
			result, err := a.Scan(context.Background(), ScanOptions{Root: home}, nil)
			if err != nil || !result.Meta.Incremental || (result.Meta.Changed == 0) != unchanged {
				t.Fatalf("fixture did not exercise the expected inventory update: %+v %v", result, err)
			}
			loaded, err := readLast(a)
			if err != nil {
				t.Fatal(err)
			}
			for _, value := range []*history.ScanOnlineOnly{result.Meta.OnlineOnly, loaded.Meta.OnlineOnly} {
				if unchanged && (value == nil || *value != observed) || !unchanged && value != nil {
					t.Fatalf("incorrect whole-inventory observation after update: %+v", value)
				}
			}
			if *previous.Meta.OnlineOnly != observed {
				t.Fatal("incremental publication mutated the earlier observation")
			}
		})
	}
}

func TestFullScanReportsUnreadContentsAndBlocksFolderReviewUntilRescan(t *testing.T) {
	a, home := cleanApp(t)
	parent := filepath.Join(home, "w", "cache")
	unread := filepath.Join(parent, "unread")
	write(t, filepath.Join(unread, "untouched.bin"), 1<<20)
	if err := os.Chmod(unread, 0); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.Chmod(unread, 0o700) })
	if _, err := os.ReadDir(unread); !errors.Is(err, os.ErrPermission) {
		t.Skipf("fixture requires an unreadable directory: %v", err)
	}
	options := ScanOptions{Root: home, Full: true}
	var finalReadErrors uint64
	res, err := a.Scan(context.Background(), options, func(p walk.Progress) {
		if p.Phase == "analyzing" {
			finalReadErrors = p.Problems
		}
	})
	if err != nil {
		t.Fatal(err)
	}
	if res.Meta.ReadCoverage == nil || *res.Meta.ReadCoverage != (history.ScanReadCoverage{Skipped: 1}) || finalReadErrors != 1 {
		t.Fatalf("scan lost the unread directory: %+v, final read errors %d", res.Meta.ReadCoverage, finalReadErrors)
	}
	loaded, err := readLast(a)
	if err != nil || loaded.Meta.ReadCoverage == nil || *loaded.Meta.ReadCoverage != *res.Meta.ReadCoverage {
		t.Fatalf("reopened scan lost its coverage: %v, %v", loaded, err)
	}
	request := clean.Request{Paths: []string{parent}}
	plan, err := a.Plan(request)
	if err != nil || len(plan.Items) != 1 || !strings.Contains(plan.Items[0].Blocked, "not fully inspected") {
		t.Fatalf("review admitted a folder with unread contents: %+v, %v", plan, err)
	}
	if err := os.Chmod(unread, 0o700); err != nil {
		t.Fatal(err)
	}
	res, err = a.Scan(context.Background(), options, nil)
	if err != nil || res.Meta.ReadCoverage != nil {
		t.Fatalf("full rescan retained a resolved read issue: %+v, %v", res, err)
	}
	plan, err = a.Plan(request)
	if err != nil || len(plan.Items) != 1 || plan.Items[0].Blocked != "" {
		t.Fatalf("new evidence did not restore the folder review: %+v, %v", plan, err)
	}
	if _, err := os.Stat(filepath.Join(unread, "untouched.bin")); err != nil {
		t.Fatal(err)
	}
}

func TestIncrementalScanPreservesPriorReadGapsWithoutRecountingThem(t *testing.T) {
	for _, journalOnly := range []bool{true, false} {
		a, home, previous := incrementalFixture(t)
		original := history.ScanReadCoverage{Skipped: 1200}
		previous.Meta.ReadCoverage = &original
		want := history.ScanReadCoverage{Earlier: true}
		if journalOnly {
			a.watch.set.takeSettled()
			want = original
		}
		res, err := a.Scan(context.Background(), ScanOptions{Root: home}, nil)
		if err != nil || !res.Meta.Incremental || (res.Meta.Changed == 0) != journalOnly {
			t.Fatalf("fixture did not exercise the expected incremental pass: %+v, %v", res, err)
		}
		if res.Meta.ReadCoverage == nil || *res.Meta.ReadCoverage != want {
			t.Fatalf("incremental coverage = %+v, want %+v", res.Meta.ReadCoverage, want)
		}
		if *previous.Meta.ReadCoverage != (history.ScanReadCoverage{Skipped: 1200}) {
			t.Fatal("coverage in the previous result changed")
		}
	}
}

func TestCancelledIncrementalScanKeepsSnapshotAndRetriesChanges(t *testing.T) {
	a, home, previous := incrementalFixture(t)
	before := previous.Tree.Node(previous.Tree.Root())
	newPath := filepath.Join(home, "w", "new.bin")
	write(t, newPath, 4<<20)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	_, err := a.Scan(ctx, ScanOptions{Root: home}, func(p walk.Progress) {
		if p.Phase == "analyzing" {
			cancel()
		}
	})
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("expected cancellation: %v", err)
	}
	held, err := a.Last()
	if err != nil {
		t.Fatal(err)
	}
	if held != previous || held.Tree.Node(held.Tree.Root()) != before {
		t.Fatal("cancellation changed the published snapshot")
	}
	if _, ok := lookupScannedFixture(t, a, held, newPath); ok {
		t.Fatal("cancelled file became visible")
	}
	retry, err := a.Scan(context.Background(), ScanOptions{Root: home}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if _, ok := lookupScannedFixture(t, a, retry, newPath); !ok || !retry.Meta.Incremental {
		t.Fatal("retry lost the cancelled scan's changes")
	}
}

func TestUnchangedIncrementalScanReportsNoChangedFolders(t *testing.T) {
	a, home, previous := incrementalFixture(t)
	a.watch.set.takeSettled()
	treePath := a.statePath("last.tree")
	savedTree := fileNow(treePath)
	if savedTree == nil {
		t.Fatal("fixture did not save a tree")
	}
	result, err := a.Scan(context.Background(), ScanOptions{Root: home}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if !result.Meta.Incremental || result.Meta.Changed != 0 {
		t.Fatalf("unchanged scan should report journal-only verification: %+v", result.Meta)
	}
	if result.Tree != previous.Tree {
		t.Fatal("unchanged scan copied the arena unnecessarily")
	}
	if !sameSave(savedTree, fileNow(treePath)) {
		t.Fatal("unchanged scan rewrote the persisted tree")
	}
	loaded, err := readLast(a)
	if err != nil || !sameScanMeta(loaded.Meta, result.Meta) || loaded.Meta.ID == previous.Meta.ID {
		t.Fatalf("unchanged scan did not publish fresh metadata: %v", err)
	}
	if snapshot, err := a.History.Load(result.Meta.ID); err != nil || !sameScanMeta(snapshot.Meta, result.Meta) {
		t.Fatalf("unchanged scan did not write its history: %v", err)
	}
}

func sameScanMeta(a, b history.Meta) bool {
	a.Time, b.Time = a.Time.UTC(), b.Time.UTC()
	return a == b
}

func TestUnchangedIncrementalScanRepairsAnUnavailableSavedTree(t *testing.T) {
	for _, mode := range []string{"missing", "modified", "replaced", "alias", "permissions"} {
		t.Run(mode, func(t *testing.T) {
			a, home, previous := incrementalFixture(t)
			a.watch.set.takeSettled()
			path := a.statePath("last.tree")
			switch mode {
			case "missing", "replaced":
				if err := os.Remove(path); err != nil {
					t.Fatal(err)
				}
			case "alias":
				if err := os.Rename(path, path+".original"); err != nil {
					t.Fatal(err)
				}
				if err := os.Symlink(path+".original", path); err != nil {
					t.Fatal(err)
				}
			case "permissions":
				if err := os.Chmod(path, 0o644); err != nil {
					t.Fatal(err)
				}
			}
			if mode == "modified" || mode == "replaced" {
				if err := os.WriteFile(path, []byte("invalid snapshot"), 0o600); err != nil {
					t.Fatal(err)
				}
			}
			result, err := a.Scan(context.Background(), ScanOptions{Root: home}, nil)
			if err != nil || result.Tree != previous.Tree || !result.Meta.Incremental || result.Meta.Changed != 0 {
				t.Fatalf("scan did not use its verified in-memory tree: %+v, %v", result, err)
			}
			loaded, err := readLast(a)
			if err != nil || !sameScanMeta(loaded.Meta, result.Meta) || loaded.Tree.Node(loaded.Tree.Root()) != previous.Tree.Node(previous.Tree.Root()) {
				t.Fatalf("scan did not restore the durable tree: %v", err)
			}
			info, err := os.Lstat(path)
			if err != nil || info.Mode() != 0o600 {
				t.Fatalf("scan did not restore the private regular file: %v, %v", info, err)
			}
		})
	}
}

func TestCleanupDoesNotReindexAReadersPublishedSnapshot(t *testing.T) {
	a, home := cleanApp(t)
	held, err := a.Last()
	if err != nil {
		t.Fatal(err)
	}
	cache := filepath.Join(home, "w", "cache")
	id, ok := lookupScannedFixture(t, a, held, cache)
	if !ok {
		t.Fatal("fixture has no cache")
	}
	node := held.Tree.Node(id)
	plan, err := a.Plan(clean.Request{FindingIDs: []string{"test.cache"}})
	if err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(context.Background(), plan.ID, nil)
	if err != nil || result.Done != 1 {
		t.Fatalf("cleanup: %+v %v", result, err)
	}
	current, err := a.Last()
	if err != nil {
		t.Fatal(err)
	}
	if _, ok := lookupScannedFixture(t, a, current, cache); ok {
		t.Fatal("new working snapshot still includes removed cache")
	}
	root := current.Tree.Node(current.Tree.Root())
	if current.Meta.Scanned != root.Alloc || current.Meta.Files != uint64(root.Files) || current.Volume.Scanned != root.Unique {
		t.Errorf("cleanup published old totals: metadata=%d/%d volume=%d tree=%d/%d/%d", current.Meta.Scanned, current.Meta.Files, current.Volume.Scanned, root.Alloc, root.Files, root.Unique)
	}
	if current.Meta.Dirs != held.Meta.Dirs-1 {
		t.Errorf("cleanup kept old folder count: before=%d after=%d", held.Meta.Dirs, current.Meta.Dirs)
	}
	if _, ok := lookupScannedFixture(t, a, held, cache); !ok {
		t.Fatal("already-running response lost its published cache node")
	}
	if got := held.Tree.Node(id); got != node {
		t.Fatalf("existing node ID was changed: %+v", got)
	}
}
