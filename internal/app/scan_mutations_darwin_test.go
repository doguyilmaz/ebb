package app

import (
	"context"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestImmediateFileGrowthAndFolderRenameMatchAFullScan(t *testing.T) {
	a, root := testApp(t)
	before, err := a.Scan(context.Background(), ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	prior := before.Tree.Node(before.Tree.Root())
	large := filepath.Join(root, ".bun/install/cache/pkg/blob")
	f, err := os.OpenFile(large, os.O_WRONLY|os.O_APPEND, 0)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.Write(make([]byte, 128<<10)); err != nil {
		t.Fatal(err)
	}
	f.Close()
	if err := os.WriteFile(filepath.Join(root, "docs/a.txt"), make([]byte, 32<<10), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(filepath.Join(root, "docs"), filepath.Join(root, "renamed docs")); err != nil {
		t.Fatal(err)
	}
	again, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil)
	if err != nil {
		t.Fatal(err)
	}
	// Immediate scans may use the safe full fallback when native event delivery
	// misses the interactive deadline. Fresh content is required either way;
	// TestNativeJournalUpdateMatchesFullScan separately requires incrementality.
	if _, found := lookupScannedFixture(t, a, again, filepath.Join(root, "renamed docs")); !found {
		t.Fatal("renamed folder missing")
	}
	if _, found := lookupScannedFixture(t, a, again, filepath.Join(root, "docs")); found {
		t.Fatal("old folder still present")
	}
	full, err := a.Scan(context.Background(), ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	assertMatchingScanTrees(t, again.Tree, full.Tree)
	got, want := again.Tree.Node(again.Tree.Root()), full.Tree.Node(full.Tree.Root())
	if got.Alloc != want.Alloc || got.Unique != want.Unique || got.Files != want.Files || got.Logical != want.Logical {
		t.Fatalf("incremental=%+v full=%+v", got, want)
	}
	if before.Tree.Node(before.Tree.Root()) != prior {
		t.Fatal("incremental scan changed the previously published tree")
	}
	if err := os.Remove(large); err != nil {
		t.Fatal(err)
	}
	deleted, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if _, found := lookupScannedFixture(t, a, deleted, large); found {
		t.Fatal("deleted file still present")
	}
	if deleted.Tree.Node(deleted.Tree.Root()).Files != 1 {
		t.Fatal("deleted-file count was not updated")
	}
	afterDeletion, err := a.Scan(context.Background(), ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	assertMatchingScanTrees(t, deleted.Tree, afterDeletion.Tree)
}

func TestImmediateScanAfterReloadFindsFileContentChanges(t *testing.T) {
	a, root := testApp(t)
	before, err := a.Scan(context.Background(), ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, "docs/a.txt"), make([]byte, 64<<10), 0600); err != nil {
		t.Fatal(err)
	}
	fresh, err := New(a.Env)
	if err != nil {
		t.Fatal(err)
	}
	again, err := fresh.Scan(context.Background(), ScanOptions{Root: root}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if again.Tree.Node(again.Tree.Root()).Alloc <= before.Tree.Node(before.Tree.Root()).Alloc {
		t.Fatal("same-folder content growth was missed after reload")
	}
	full, err := fresh.Scan(context.Background(), ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	assertMatchingScanTrees(t, again.Tree, full.Tree)
	if again.Meta.Scanned != full.Meta.Scanned || again.Meta.Files != full.Meta.Files {
		t.Fatalf("reloaded incremental=%+v full=%+v", again.Meta, full.Meta)
	}
}

func TestReplacedWatchedRootFallsBackToAFullScan(t *testing.T) {
	a, root := testApp(t)
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	a.watchCtx = ctx
	defer func() {
		cancel()
		if a.watch != nil {
			a.watch.stop()
			<-a.watch.ended
		}
	}()
	if _, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	if !a.watch.set.waitReady(ctx) {
		t.Fatal("watcher did not become ready")
	}
	if err := os.Rename(root, root+"-old"); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(root, 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, "new.txt"), []byte("new root"), 0600); err != nil {
		t.Fatal(err)
	}
	again, err := a.Scan(ctx, ScanOptions{Root: root}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if again.Meta.Incremental || again.Meta.Files != 1 {
		t.Fatalf("replacement root must be fully scanned: %+v", again.Meta)
	}
}
