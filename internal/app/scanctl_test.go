package app

import (
	"fmt"
	"testing"

	"github.com/doguyilmaz/ebb/internal/walk"
)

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
