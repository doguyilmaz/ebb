package server

import (
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestBoundScanHTTPSelectionRejectsReplacementWithoutChangingLast(t *testing.T) {
	c, root := scanned(t)
	t.Cleanup(func() { <-c.app.BeginShutdown() })
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	previous, err := c.app.Last()
	if err != nil {
		t.Fatal(err)
	}
	request, _ := json.Marshal(map[string]string{"path": root})
	code, selection := c.post("/api/v1/storage/selection", "", true, string(request))
	if code != 200 || selection["path"] != root {
		t.Fatalf("selection: %d %+v", code, selection)
	}
	identity, ok := selection["identity"].(string)
	if !ok || !strings.HasPrefix(identity, "mac1:") || c.app.ScanState().Running {
		t.Fatalf("unexpected selection: %+v", selection)
	}
	if err := os.Rename(root, root+".old"); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(root, 0700); err != nil {
		t.Fatal(err)
	}
	request, _ = json.Marshal(map[string]any{"root": root, "expectedRootIdentity": identity, "full": false})
	if code, response := c.post("/api/v1/storage/scans", "", true, string(request)); code != 202 {
		t.Fatalf("admission: %d %+v", code, response)
	}
	deadline := time.Now().Add(5 * time.Second)
	for c.app.ScanState().Running && time.Now().Before(deadline) {
		time.Sleep(5 * time.Millisecond)
	}
	state := c.app.ScanState()
	if state.Running || !strings.Contains(state.Error, "selected scan location changed") {
		t.Fatalf("stale root not reported: %+v", state)
	}
	last, err := c.app.Last()
	if err != nil || last.Meta.ID != previous.Meta.ID {
		t.Fatalf("failed scan replaced last: %v", err)
	}
	if code, _ := c.post("/api/v1/scans", "", true, `{"expectedRootIdentity":"missing-root"}`); code != 400 {
		t.Fatalf("implicit root accepted: %d", code)
	}
	if code, _ := c.post("/api/v1/storage/scans", "", true, `{}`); code != 400 {
		t.Fatalf("bound endpoint silently became a default scan: %d", code)
	}
	if c.app.ScanState().Running {
		t.Fatal("missing identity started a scan")
	}
}

func TestStorageSelectionBindsCatalogObservationWithoutStartingScan(t *testing.T) {
	c, root := scanned(t)
	t.Cleanup(func() { <-c.app.BeginShutdown() })
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	body, _ := json.Marshal(map[string]string{"path": root})
	code, selected := c.post("/api/v1/storage/selection", "", true, string(body))
	if code != 200 {
		t.Fatalf("capture: %d %+v", code, selected)
	}
	identity, ok := selected["identity"].(string)
	if !ok {
		t.Fatal("missing identity")
	}
	parts := strings.Split(identity, ":")
	if len(parts) != 5 {
		t.Fatalf("identity shape: %q", identity)
	}
	object := parts[1] + ":" + parts[2]
	for _, expected := range []string{object, "changed-object"} {
		body, _ = json.Marshal(map[string]string{"path": root, "expectedObjectIdentity": expected})
		code, response := c.post("/api/v1/storage/selection", "", true, string(body))
		if expected == object {
			if code != 200 || response["identity"] != identity || response["objectIdentity"] != object {
				t.Fatalf("matching observation: %d %+v", code, response)
			}
		} else if code != 409 || response["code"] != "scan-location-changed" {
			t.Fatalf("changed observation: %d %+v", code, response)
		}
		if c.app.ScanState().Running {
			t.Fatal("metadata capture started a scan")
		}
	}
}

func TestStorageSelectionRefusesRootReplacedAfterCatalog(t *testing.T) {
	c, root := scanned(t)
	t.Cleanup(func() { <-c.app.BeginShutdown() })
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	previous, err := c.app.Last()
	if err != nil {
		t.Fatal(err)
	}
	body, _ := json.Marshal(map[string]string{"path": root})
	code, selected := c.post("/api/v1/storage/selection", "", true, string(body))
	identity, ok := selected["identity"].(string)
	if code != 200 || !ok || identity == "" {
		t.Fatalf("initial root capture: %d %+v", code, selected)
	}
	body, _ = json.Marshal(map[string]string{"path": root, "expectedRootIdentity": identity})
	if code, current := c.post("/api/v1/storage/selection", "", true, string(body)); code != 200 || current["identity"] != identity {
		t.Fatalf("matching root capture: %d %+v", code, current)
	}
	if err := os.Rename(root, root+".old"); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(root, 0700); err != nil {
		t.Fatal(err)
	}
	if code, changed := c.post("/api/v1/storage/selection", "", true, string(body)); code != 409 || changed["code"] != "scan-location-changed" {
		t.Fatalf("the listed root was silently replaced: %d %+v", code, changed)
	}
	last, err := c.app.Last()
	if err != nil || last.Meta.ID != previous.Meta.ID || c.app.ScanState().Running {
		t.Fatalf("metadata selection changed the saved scan: %v", err)
	}
}
