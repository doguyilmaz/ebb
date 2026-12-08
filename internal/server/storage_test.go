package server

import (
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/storage"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestStorageSelectionReportsSpecificNativeFailuresOnlyWhenRequested(t *testing.T) {
	for _, tc := range []struct {
		err  error
		code string
	}{
		{walk.ErrScanRootDataless, "scan-location-online-only"},
		{walk.ErrScanRootNoVolumeID, "scan-location-identity-unavailable"},
		{walk.ErrScanRootAccessDenied, "scan-location-access-denied"},
		{errors.New("metadata could not be opened"), "scan-location-unavailable"},
	} {
		for _, report := range []bool{false, true} {
			want := "scan-location-unavailable"
			if report {
				want = tc.code
			}
			var response *httpError
			err := storageSelectionError(fmt.Errorf("capture: %w", tc.err), report)
			if !errors.As(err, &response) || response.status != http.StatusConflict || response.code != want {
				t.Fatalf("report=%v, capture=%v: expected %s, got %+v", report, tc.err, want, response)
			}
		}
	}
}

func TestStorageLocationsReturnsDisplayOnlyCatalog(t *testing.T) {
	c := newClient(t)
	response := c.req("GET", "/api/v1/storage/locations", map[string]string{"Authorization": "Bearer secret"})
	if response.StatusCode != http.StatusOK {
		t.Fatalf("catalog status %d", response.StatusCode)
	}
	var catalog storage.Catalog
	if err := json.NewDecoder(response.Body).Decode(&catalog); err != nil {
		t.Fatal(err)
	}
	if catalog.CheckedAt.IsZero() || catalog.Disks == nil || catalog.Folders == nil || catalog.Issues == nil {
		t.Fatalf("incomplete response: %+v", catalog)
	}
	// Catalog reads must not initiate a scan or create a private review.
	if c.app.ScanState().Running {
		t.Fatal("catalog started a scan")
	}
}

func TestStorageDisksReturnsNonMutatingNativeMountInventory(t *testing.T) {
	c := newClient(t)
	headers := map[string]string{"Authorization": "Bearer secret"}
	response := c.req("GET", "/api/v1/storage/disks", headers)
	if response.StatusCode != http.StatusOK {
		t.Fatalf("disk list status %d", response.StatusCode)
	}
	var disks []storage.Disk
	if err := json.NewDecoder(response.Body).Decode(&disks); err != nil || disks == nil {
		t.Fatalf("invalid disk list: %+v %v", disks, err)
	}
	for _, disk := range disks {
		if disk.Network && disk.ScanIdentity != "" {
			t.Fatalf("network disk showed verified identity: %+v", disk)
		}
	}
	legacy := c.req("GET", "/api/v1/volumes", headers)
	var legacyDisks json.RawMessage
	if err := json.NewDecoder(legacy.Body).Decode(&legacyDisks); err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(legacyDisks), `"scanIdentity"`) || strings.Contains(string(legacyDisks), `"MountID"`) || c.app.ScanState().Running {
		t.Fatalf("native discovery changed the public inventory or started a scan: %s", legacyDisks)
	}
}
