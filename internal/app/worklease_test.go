package app

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"sync"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestSeparateAppsCannotPublishScansToTheSameStateConcurrently(t *testing.T) {
	first, root := testApp(t)
	second, err := New(first.Env)
	if err != nil {
		t.Fatal(err)
	}
	entered, release := make(chan struct{}), make(chan struct{})
	var pause, unblock sync.Once
	resume := func() { unblock.Do(func() { close(release) }) }
	defer resume()
	finished := make(chan error, 1)
	go func() {
		_, err := first.Scan(context.Background(), ScanOptions{Root: root}, func(walk.Progress) {
			pause.Do(func() { close(entered); <-release })
		})
		finished <- err
	}()
	select {
	case <-entered:
	case <-time.After(5 * time.Second):
		t.Fatal("first scan did not reach its held progress callback")
	}
	_, secondError := second.Scan(context.Background(), ScanOptions{Root: root}, nil)
	resume()
	if err := <-finished; err != nil {
		t.Fatal(err)
	}
	if !errors.Is(secondError, ErrWorkBusy) {
		t.Fatalf("second writer must be refused by the shared operation lease: %v", secondError)
	}
	if _, err := second.Scan(context.Background(), ScanOptions{Root: root}, nil); err != nil {
		t.Fatalf("released lease was not reusable: %v", err)
	}
}

func TestSeparateCleanupWritersRefreshTheirCachedBase(t *testing.T) {
	first, home := cleanApp(t)
	second, err := New(first.Env)
	if err != nil {
		t.Fatal(err)
	}
	cache, err := first.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "cli"})
	if err != nil {
		t.Fatal(err)
	}
	installer, err := second.Plan(clean.Request{FindingIDs: []string{"test.dl"}, Source: "ui"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := second.Approve(installer.ID); err != nil {
		t.Fatal(err)
	}
	notifications := 0
	second.SetExternalReloadHandler(func(r *ScanResult) {
		notifications++
		if _, found := r.Tree.Lookup(filepath.Join(home, "w", "cache")); found {
			t.Error("reload notification retained a removed cache")
		}
		if current, _ := second.Last(); current != r {
			t.Error("reload notification ran before publication")
		}
	})
	if result, err := first.Execute(context.Background(), cache.ID, nil); err != nil || result.Done != 1 {
		t.Fatalf("first cleanup: %+v %v", result, err)
	}
	if result, err := second.Execute(context.Background(), installer.ID, nil); err != nil || result.Done != 1 {
		t.Fatalf("second cleanup: %+v %v", result, err)
	}
	if notifications != 1 {
		t.Fatalf("foreign refresh notifications: %d", notifications)
	}
	fresh, err := New(first.Env)
	if err != nil {
		t.Fatal(err)
	}
	saved, err := fresh.Last()
	if err != nil {
		t.Fatal(err)
	}
	for _, path := range []string{filepath.Join(home, "w", "cache"), filepath.Join(home, "w", "old.dmg")} {
		if _, found := saved.Tree.Lookup(path); found {
			t.Fatalf("a later writer resurrected a removed path in the saved tree: %s", path)
		}
	}
}

func TestOperationLeaseRemainsHeldThroughCompletionCallbacks(t *testing.T) {
	first, root := testApp(t)
	second, err := New(first.Env)
	if err != nil {
		t.Fatal(err)
	}
	entered, release := make(chan struct{}), make(chan struct{})
	var once sync.Once
	resume := func() { once.Do(func() { close(release) }) }
	defer resume()
	if err := first.StartScan(ScanOptions{Root: root, Full: true}, nil, func(_ *ScanResult, _ error) { close(entered); <-release }); err != nil {
		t.Fatal(err)
	}
	<-entered
	if _, err := second.Scan(context.Background(), ScanOptions{Root: root}, nil); !errors.Is(err, ErrWorkBusy) {
		t.Fatalf("callback lost its lease: %v", err)
	}
	resume()
	<-first.BeginShutdown()
	if _, err := second.Scan(context.Background(), ScanOptions{Root: root}, nil); err != nil {
		t.Fatalf("callback retained the lease after returning: %v", err)
	}
}

func TestInvalidLeaseDoesNotLeaveAnAppBusy(t *testing.T) {
	a, root := testApp(t)
	path := a.statePath("operation.lock")
	if err := os.MkdirAll(path, 0o700); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil); err == nil {
		t.Fatal("invalid lease path accepted")
	}
	if a.ScanState().Running {
		t.Fatal("failed lease acquisition left scan running")
	}
	if err := os.Remove(path); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil); err != nil {
		t.Fatalf("valid retry failed: %v", err)
	}
	<-a.BeginShutdown()
}

func TestFailedScanKeepsItsLastCoherentSnapshotWhenDiskStateIsUnreadable(t *testing.T) {
	a, root := testApp(t)
	prior, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(a.statePath("last.json"), []byte("{"), 0o600); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Scan(context.Background(), ScanOptions{Root: filepath.Join(root, "missing")}, nil); err == nil {
		t.Fatal("fixture scan did not fail")
	}
	if retained, err := a.Last(); err != nil || retained != prior {
		t.Fatalf("failed refresh erased the coherent result: %v", err)
	}
}
