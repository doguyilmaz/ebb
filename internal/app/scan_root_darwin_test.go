package app

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/walk"
)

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
