package app

import (
	"context"
	"fmt"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/history"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestCancellationDuringWatcherHandoffKeepsPublishedResult(t *testing.T) {
	a, root := testApp(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer func() {
		cancel()
		a.watchers.Wait()
	}()
	// rewatch retires the old watcher after the scan is saved, but before
	// StartScan reports completion. Cancel at that exact boundary.
	a.watchCtx = ctx
	a.watch = &watcher{root: root, stop: func() { a.stop() }}
	var published *ScanResult
	done := make(chan error, 1)
	err := a.StartScan(ScanOptions{Root: root, Full: true}, nil, func(result *ScanResult, err error) {
		published = result
		done <- err
	})
	if err != nil {
		t.Fatal(err)
	}
	if err := <-done; err != nil || published == nil {
		t.Fatalf("expected the published scan, got %v", err)
	}
	a.operations.Wait()
	st := a.Status("test")
	if st.Last == nil || st.Last.ID != published.Meta.ID || st.Scan.Stopped || st.Scan.Error != "" {
		t.Fatalf("completion disagrees with the saved scan: %+v", st)
	}
}

func TestScanStatePreservesSpecificBindingRefusals(t *testing.T) {
	const root = "/Fixture/Scan"
	for _, test := range []struct {
		err  error
		code string
	}{
		{fmt.Errorf("%w: %w", walk.ErrScanRootChanged, walk.ErrScanRootDataless), "scan-location-online-only"},
		{fmt.Errorf("%w: %w", walk.ErrScanRootChanged, walk.ErrScanRootNoVolumeID), "scan-location-identity-unavailable"},
		{fmt.Errorf("%w: %w", walk.ErrScanRootChanged, walk.ErrScanRootAccessDenied), "scan-location-access-denied"},
		{walk.ErrScanRootChanged, "scan-location-changed"},
	} {
		a := &App{scanRoot: root, running: true}
		a.end(test.err)
		if got := a.ScanState(); got.Running || got.Root != root || got.ErrorCode != test.code || got.Error == "" {
			t.Errorf("expected stopped scan at %s with %q, got %+v", root, test.code, got)
		}
	}
}

func TestProgressUsesOnlyMatchingFullInventories(t *testing.T) {
	const root = "/Fixture/Scan"
	saved := history.Meta{Root: root, RootIdentity: "disk-a", Files: 100, Dirs: 20}
	a := &App{cur: &ScanResult{Meta: saved}}
	if got := a.estimatedScanItems(root, "disk-a"); got != 120 {
		t.Fatalf("estimated %d items", got)
	}
	for _, other := range []struct{ path, id string }{{root, "disk-b"}, {root + "/Child", "disk-a"}, {root, ""}} {
		if got := a.estimatedScanItems(other.path, other.id); got != 0 {
			t.Errorf("unrelated estimate: %d", got)
		}
	}
	a.cur.Meta.Incremental = true
	if a.estimatedScanItems(root, "disk-a") != 0 {
		t.Error("used partial folder counts")
	}
	a.cur.Meta = saved
	a.cur.Meta.ReadCoverage = &history.ScanReadCoverage{Skipped: 1}
	if a.estimatedScanItems(root, "disk-a") != 0 {
		t.Error("used incomplete inventory")
	}
}

func TestFullScanReportsStableEstimateInEventsAndStatus(t *testing.T) {
	a, root := testApp(t)
	opt := ScanOptions{Root: root, Full: true}
	first, err := a.Scan(context.Background(), opt, nil)
	if err != nil {
		t.Fatal(err)
	}
	total := first.Meta.Files + first.Meta.Dirs
	if total <= 1 {
		t.Fatal("expected a populated fixture")
	}
	var events []api.Progress
	done := make(chan error, 1)
	err = a.StartScan(opt, func(p api.Progress) {
		if got := a.ScanState().Progress; got == nil || *got != p {
			t.Error("status disagrees with event")
		}
		events = append(events, p)
	}, func(_ *ScanResult, err error) { done <- err })
	if err != nil {
		t.Fatal(err)
	}
	if err := <-done; err != nil {
		t.Fatal(err)
	}
	if len(events) < 2 || events[0].Phase != "reading-files" || events[len(events)-1].Phase != "analyzing" {
		t.Fatalf("unexpected phase order: %+v", events)
	}
	for _, p := range events {
		if p.EstimatedItems != total {
			t.Fatalf("estimate changed: %d, want %d", p.EstimatedItems, total)
		}
	}
}
