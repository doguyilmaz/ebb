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
