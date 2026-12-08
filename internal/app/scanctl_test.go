package app

import (
	"context"
	"fmt"
	"testing"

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
