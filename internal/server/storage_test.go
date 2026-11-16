package server

import (
	"encoding/json"
	"net/http"
	"testing"

	"github.com/doguyilmaz/ebb/internal/storage"
)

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
