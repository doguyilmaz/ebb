package server

import (
	"context"
	"os"
	"reflect"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/volume"
)

func TestCurrentCapacityIsFreshWithoutRewritingTheScan(t *testing.T) {
	c, root := scanned(t)
	scan, err := c.app.Last()
	if err != nil {
		t.Fatal(err)
	}
	if scan.Meta.FSEvents == "" {
		t.Skip("fixture volume has no FSEvents identity")
	}
	// Deliberately old snapshot counters must never masquerade as a fresh read.
	scan.Volume.Free, scan.Volume.Used = 1, scan.Volume.Capacity-1
	before := scan.Volume
	meta := scan.Meta
	var current volume.CurrentCapacity
	if code, body := c.get("/api/v1/volume/current?scan="+scan.Meta.ID, &current); code != 200 {
		t.Fatalf("%d %s", code, body)
	}
	if current.ScanID != scan.Meta.ID || current.Root != root || current.Free <= 1 || current.CheckedAt.IsZero() || current.Used != current.Capacity-current.Free {
		t.Fatalf("unexpected reading: %+v", current)
	}
	var saved volume.Breakdown
	if code, body := c.get("/api/v1/volume", &saved); code != 200 || !reflect.DeepEqual(saved, before) {
		t.Fatalf("snapshot changed: %d %s", code, body)
	}
	latest, err := c.app.Last()
	if err != nil || !reflect.DeepEqual(latest.Meta, meta) {
		t.Fatalf("current read rescanned: %v", err)
	}
	for _, id := range []string{"", "retired-scan"} {
		var response api.Error
		if code, body := c.get("/api/v1/volume/current?scan="+id, &response); code != 409 || response.Code != "scan-changed" {
			t.Fatalf("%d %s", code, body)
		}
	}
	if err := os.Rename(root, root+"-offline"); err != nil {
		t.Fatal(err)
	}
	defer os.Rename(root+"-offline", root)
	var response api.Error
	if code, body := c.get("/api/v1/volume/current?scan="+scan.Meta.ID, &response); code != 409 || response.Code != "volume-unavailable" {
		t.Fatalf("%d %s", code, body)
	}
}

func TestCurrentCapacityRequiresAScanAndRejectsSupersededSnapshot(t *testing.T) {
	c := newClient(t)
	var response api.Error
	if code, body := c.get("/api/v1/volume/current?scan=unknown", &response); code != 409 || response.Code != "never-scanned" {
		t.Fatalf("%d %s", code, body)
	}
	c, root := scanned(t)
	old, _ := c.app.Last()
	if _, err := c.app.Scan(context.Background(), app.ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	if code, body := c.get("/api/v1/volume/current?scan="+old.Meta.ID, &response); code != 409 || response.Code != "scan-changed" {
		t.Fatalf("%d %s", code, body)
	}
}
