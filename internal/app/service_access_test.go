package app

import (
	"context"
	"errors"
	"path/filepath"
	"sync"
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestServiceChangeRefusesWorkAndReviewsWithoutHidingResults(t *testing.T) {
	a, root := cleanApp(t)
	before, _ := a.Last()
	p, err := a.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "ui"})
	if err != nil {
		t.Fatal(err)
	}
	lease, err := state.TryLease(filepath.Join(sys.StateDir(a.Env), state.ServiceTransitionLock))
	if err != nil {
		t.Fatal(err)
	}
	defer lease.Close()
	_, scan := a.Scan(context.Background(), ScanOptions{Root: root}, nil)
	start := a.StartScan(ScanOptions{Root: root}, nil, nil)
	_, search := a.FindDuplicates(context.Background(), root, 0, nil)
	startSearch := a.StartDuplicates(root, 0, nil, nil)
	_, plan := a.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "ui"})
	_, approve := a.Approve(p.ID)
	_, execute := a.Execute(context.Background(), p.ID, nil)
	undo := a.Undo("unknown")
	for _, err := range []error{scan, start, search, startSearch, plan, approve, execute, undo} {
		if !errors.Is(err, ErrServiceChanging) {
			t.Errorf("work escaped service change: %v", err)
		}
	}
	if current, err := a.Last(); err != nil || current != before {
		t.Fatal("service change hid the completed result")
	}
	if kept, err := a.GetPlan(p.ID); err != nil || kept.Approved {
		t.Fatal("service change modified the pending review")
	}
	lease.Close()
	if _, err := a.Scan(context.Background(), ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatalf("work did not reopen: %v", err)
	}
}

func TestServiceChangeCannotInterruptACompletionCallback(t *testing.T) {
	a, root := testApp(t)
	entered, release := make(chan struct{}), make(chan struct{})
	var once sync.Once
	resume := func() { once.Do(func() { close(release) }) }
	defer resume()
	if err := a.StartScan(ScanOptions{Root: root}, nil, func(*ScanResult, error) { close(entered); <-release }); err != nil {
		t.Fatal(err)
	}
	<-entered
	lease, err := state.TryLease(filepath.Join(sys.StateDir(a.Env), state.ServiceTransitionLock))
	if lease != nil {
		lease.Close()
	}
	if !errors.Is(err, state.ErrLeaseBusy) {
		t.Error("controller entered a held callback")
	}
	resume()
	<-a.BeginShutdown()
	if next, err := state.TryLease(filepath.Join(sys.StateDir(a.Env), state.ServiceTransitionLock)); err != nil {
		t.Fatal(err)
	} else {
		next.Close()
	}
}

func TestServiceChangeCannotPassAReviewStillBeingPrepared(t *testing.T) {
	a, _ := cleanApp(t)
	fresh, err := New(a.Env)
	if err != nil {
		t.Fatal(err)
	}
	_, reading, release := holdReads(t)
	planned := make(chan error, 1)
	go func() {
		_, err := fresh.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "ui"})
		planned <- err
	}()
	<-reading
	lease, err := state.TryLease(filepath.Join(sys.StateDir(a.Env), state.ServiceTransitionLock))
	if lease != nil {
		lease.Close()
	}
	close(release)
	if err := <-planned; err != nil {
		t.Fatal(err)
	}
	if !errors.Is(err, state.ErrLeaseBusy) {
		t.Fatal("controller entered a review under construction")
	}
	lease, err = state.TryLease(filepath.Join(sys.StateDir(a.Env), state.ServiceTransitionLock))
	if err != nil {
		t.Fatal(err)
	}
	defer lease.Close()
	if _, err := fresh.PrepareHandoff(); !errors.Is(err, ErrPendingReviews) {
		t.Fatal("controller could discard the finished review")
	}
}
