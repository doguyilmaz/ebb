package app

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestBoundBrowseAndReviewsKeepTheSavedSourceAfterReplacement(t *testing.T) {
	a, root := testApp(t)
	ctx := context.Background()
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	documents := filepath.Join(root, "docs")
	stored := filepath.Join(documents, "stored.bin")
	write(t, stored, 2<<20)
	identity, err := walk.CaptureScanRootIdentity(ctx, root)
	if err != nil {
		t.Fatal(err)
	}
	previous, err := a.Scan(ctx, ScanOptions{Root: root, ExpectedRootIdentity: identity, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	request := clean.Request{Paths: []string{stored}, Source: "ui"}
	review, err := a.PlanContext(ctx, request)
	if err != nil || len(review.Items) != 1 || review.Items[0].Blocked != "" {
		t.Fatalf("first review: %+v %v", review, err)
	}
	if review.ScanLocation == nil || *review.ScanLocation != (clean.PlanScanLocation{Path: previous.Meta.Root, Identity: identity}) {
		t.Fatalf("review did not carry its bound scan location: %+v", review.ScanLocation)
	}
	original := root + ".original"
	if err := os.Rename(root, original); err != nil {
		t.Fatal(err)
	}
	replacement := filepath.Join(documents, "replacement.txt")
	write(t, replacement, 144)

	list, err := a.Directory(ctx, documents, "", 10)
	if !errors.Is(err, walk.ErrScanRootChanged) || len(list.Items) != 0 {
		t.Errorf("live list mixed sources: %+v %v", list, err)
	}
	combined, err := a.Children(documents, 10, true)
	if !errors.Is(err, walk.ErrScanRootChanged) || len(combined.Small) != 0 {
		t.Errorf("small-file list mixed sources: %+v %v", combined, err)
	}
	if details, err := a.ExplainContext(ctx, replacement); !errors.Is(err, walk.ErrScanRootChanged) || details.Item.Path != "" {
		t.Errorf("live details accepted the replacement: %+v %v", details, err)
	}
	if children, err := a.Children(documents, 10, false); err != nil || len(children.Items) != 1 || children.Items[0].Path != stored {
		t.Errorf("saved list no longer readable: %+v %v", children, err)
	}
	if _, err := a.PlanContext(ctx, request); !errors.Is(err, walk.ErrScanRootChanged) {
		t.Errorf("review used a different source: %v", err)
	}
	if _, err := a.Approve(review.ID); !errors.Is(err, walk.ErrScanRootChanged) {
		t.Errorf("approved a review for a different source: %v", err)
	}
	if saved, err := a.Review(review.ID); err != nil || saved.Plan.ScanLocation == nil || *saved.Plan.ScanLocation != *review.ScanLocation {
		t.Errorf("saved review lost its original location: %+v %v", saved, err)
	}
	if result, err := a.Execute(ctx, review.ID, nil); !errors.Is(err, walk.ErrScanRootChanged) || result.Done != 0 {
		t.Errorf("accepted detached review: %+v %v", result, err)
	}
	if ops, err := a.Ops(10); err != nil || len(ops) != 0 {
		t.Errorf("stale review wrote operation history: %+v %v", ops, err)
	}
	if last, err := a.Last(); err != nil || last.Meta.ID != previous.Meta.ID {
		t.Errorf("saved scan changed after replacement: %+v %v", last, err)
	}
}

func TestBoundReviewPreservesCompletedReceiptsWhenSourceChangesBetweenItems(t *testing.T) {
	a, root := testApp(t)
	ctx := context.Background()
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	first := filepath.Join(root, "docs", "first.bin")
	second := filepath.Join(root, "docs", "second.bin")
	write(t, first, 2<<20)
	write(t, second, 2<<20)
	identity, err := walk.CaptureScanRootIdentity(ctx, root)
	if err != nil {
		t.Fatal(err)
	}
	previous, err := a.Scan(ctx, ScanOptions{Root: root, ExpectedRootIdentity: identity, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	review, err := a.PlanContext(ctx, clean.Request{Paths: []string{first, second}, Source: "ui"})
	if err != nil {
		t.Fatal(err)
	}
	// A new scan of the exact same selected source keeps the reviewed identity.
	previous, err = a.Scan(ctx, ScanOptions{Root: root, ExpectedRootIdentity: identity, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(review.ID); err != nil {
		t.Fatal(err)
	}
	original := root + ".original"
	result, err := a.Execute(ctx, review.ID, func(event clean.Event) {
		if event.Item != 1 || event.State != "running" {
			return
		}
		if err := os.Rename(root, original); err != nil {
			t.Fatal(err)
		}
		write(t, second, 23)
	})
	if !errors.Is(err, walk.ErrScanRootChanged) || result.Done != 1 || result.Unprocessed != 1 || len(result.Ops) != 1 ||
		result.Ops[0].Path != first || result.Ops[0].Result != "done" || result.Ops[0].TrashURL == "" {
		t.Fatalf("partial result: %+v %v", result, err)
	}
	for path, size := range map[string]int64{second: 23, filepath.Join(original, "docs", "second.bin"): 2 << 20} {
		info, err := os.Stat(path)
		if err != nil || info.Size() != size {
			t.Errorf("unprocessed file changed at %s: %v %v", path, info, err)
		}
	}
	if ops, err := a.Ops(10); err != nil || len(ops) != 1 || ops[0].ID != result.Ops[0].ID {
		t.Errorf("completed receipt missing or extra record written: %+v %v", ops, err)
	}
	if last, err := a.Last(); err != nil || last.Meta != previous.Meta {
		t.Errorf("detached source changed saved results: %+v %v", last, err)
	}
}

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
