package app

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestSelectedFolderUsesLiveJournalWithoutDroppingIdentity(t *testing.T) {
	a, root := testApp(t)
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	a.watchCtx = ctx
	t.Cleanup(func() { <-a.BeginShutdown() })
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	identity, err := walk.CaptureScanRootIdentity(ctx, root)
	if err != nil {
		t.Fatal(err)
	}
	first, err := a.Scan(ctx, ScanOptions{Root: root, ExpectedRootIdentity: identity, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	previousFiles := first.Meta.Files
	changed := filepath.Join(root, "docs", "analysis.bin")
	if err := os.WriteFile(changed, bytes.Repeat([]byte{0x4d}, 3<<20), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.Remove(filepath.Join(root, "docs", "a.txt")); err != nil {
		t.Fatal(err)
	}
	// The same-root check from a local CLI also inherits the bound identity.
	updated, err := a.Scan(ctx, ScanOptions{Root: root, Gentle: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if !updated.Meta.Incremental || updated.Meta.RootIdentity != identity || updated.Meta.Changed == 0 || updated.Meta.Files != previousFiles {
		t.Fatalf("live selected-root refresh: %+v", updated.Meta)
	}
	if _, ok := first.Tree.Lookup(filepath.Join(first.Tree.RootPath(), "docs", "analysis.bin")); ok {
		t.Fatal("previous result was mutated")
	}
	if id, ok := updated.Tree.Lookup(filepath.Join(updated.Tree.RootPath(), "docs", "analysis.bin")); !ok || updated.Tree.Node(id).Logical != 3<<20 {
		t.Fatalf("incremental result did not publish the changed file from %s", updated.Tree.RootPath())
	}
	full, err := a.Scan(ctx, ScanOptions{Root: root, ExpectedRootIdentity: identity, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	assertMatchingScanTrees(t, updated.Tree, full.Tree)
	if full.Meta.Incremental {
		t.Fatal("full request used incremental reading")
	}
}

func TestSelectedFolderNeedsAFullWalkAfterReload(t *testing.T) {
	a, root := testApp(t)
	ctx := context.Background()
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	identity, err := walk.CaptureScanRootIdentity(ctx, root)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Scan(ctx, ScanOptions{Root: root, ExpectedRootIdentity: identity, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	<-a.BeginShutdown()
	offline := filepath.Join(root, "offline")
	if err := os.Mkdir(offline, 0700); err != nil {
		t.Fatal(err)
	}
	changed := filepath.Join(offline, "render.dat")
	if err := os.WriteFile(changed, bytes.Repeat([]byte{0x4d}, 3<<20), 0600); err != nil {
		t.Fatal(err)
	}
	fresh, err := New(a.Env)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { <-fresh.BeginShutdown() })
	result, err := fresh.Scan(ctx, ScanOptions{Root: root}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if result.Meta.Incremental || result.Meta.RootIdentity != identity {
		t.Fatalf("reloaded check must walk the same bound folder: %+v", result.Meta)
	}
	if id, ok := result.Tree.Lookup(filepath.Join(result.Tree.RootPath(), "offline", "render.dat")); !ok || result.Tree.Node(id).Logical != 3<<20 {
		t.Fatalf("offline file missing from %s after full fallback", result.Tree.RootPath())
	}
}

func TestBoundScanPreservesPublishedFilesWhenRootChangesBeforeAnalysis(t *testing.T) {
	a, root := testApp(t)
	t.Cleanup(func() { <-a.BeginShutdown() })
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	identity, err := walk.CaptureScanRootIdentity(context.Background(), root)
	if err != nil {
		t.Fatal(err)
	}
	previous, err := a.Scan(context.Background(), ScanOptions{Root: root, ExpectedRootIdentity: identity}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if previous.Meta.Incremental {
		t.Fatal("bound scan became incremental")
	}
	if previous.Meta.RootIdentity != identity {
		t.Fatal("published scan lost its observed root identity")
	}
	fresh, err := New(a.Env)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { <-fresh.BeginShutdown() })
	reloaded, err := fresh.Last()
	if err != nil || reloaded.Meta.RootIdentity != identity {
		t.Fatalf("saved root identity was not retained: %v", err)
	}
	saved := map[string][]byte{}
	for _, name := range []string{"last.tree", "last.json", "snapshots/index.json"} {
		path := filepath.Join(sys.StateDir(a.Env), name)
		saved[path], err = os.ReadFile(path)
		if err != nil {
			t.Fatal(err)
		}
	}
	replaced := false
	result, err := a.Scan(context.Background(), ScanOptions{Root: root, ExpectedRootIdentity: identity}, func(p walk.Progress) {
		if p.Phase == "analyzing" && !replaced {
			replaced = true
			if err := os.Rename(root, root+".old"); err != nil {
				t.Fatal(err)
			}
			if err := os.Mkdir(root, 0700); err != nil {
				t.Fatal(err)
			}
		}
	})
	if !replaced || !errors.Is(err, walk.ErrScanRootChanged) || result != nil {
		t.Fatalf("changed scan outcome: %+v %v", result, err)
	}
	if scan := a.ScanState(); scan.Running || scan.Root != root || scan.ErrorCode != "scan-location-changed" {
		t.Fatalf("changed scan state: %+v", scan)
	}
	last, err := a.Last()
	if err != nil || last.Meta.ID != previous.Meta.ID {
		t.Fatalf("published scan changed: %v", err)
	}
	for path, before := range saved {
		after, err := os.ReadFile(path)
		if err != nil || !bytes.Equal(before, after) {
			t.Fatalf("published file changed: %s %v", path, err)
		}
	}
}

func TestBoundScanRefusesStaleRootBeforeBackgroundWorkCanPublish(t *testing.T) {
	a, root := testApp(t)
	t.Cleanup(func() { <-a.BeginShutdown() })
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	identity, err := walk.CaptureScanRootIdentity(context.Background(), root)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(root, root+".old"); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(root, 0700); err != nil {
		t.Fatal(err)
	}
	done := make(chan error, 1)
	if err := a.StartScan(ScanOptions{Root: root, ExpectedRootIdentity: identity}, nil, func(result *ScanResult, err error) {
		if result != nil {
			t.Error("stale scan returned data")
		}
		done <- err
	}); err != nil {
		t.Fatal(err)
	}
	if err := <-done; !errors.Is(err, walk.ErrScanRootChanged) {
		t.Fatal(err)
	}
	if scan := a.ScanState(); scan.Running || scan.Root != root || scan.ErrorCode != "scan-location-changed" {
		t.Fatalf("stale scan state: %+v", scan)
	}
	if _, err := a.Last(); err == nil {
		t.Fatal("failed scan was published")
	}
}
