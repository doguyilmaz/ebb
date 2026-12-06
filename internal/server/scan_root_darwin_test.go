package server

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestStorageAccessDenialKeepsTheSavedScanAndRecoversTheSameRoot(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root can read directories regardless of their mode")
	}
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
	post := func(path string, values map[string]any) (int, map[string]any) {
		body, err := json.Marshal(values)
		if err != nil {
			t.Fatal(err)
		}
		return c.post(path, "", true, string(body))
	}
	const endpoint = "/api/v1/storage/selection"
	code, selected := post(endpoint, map[string]any{"path": root})
	identity, _ := selected["identity"].(string)
	if code != 200 || identity == "" || selected["readable"] != nil {
		t.Fatalf("expected a metadata-only selection: %d %+v", code, selected)
	}
	check := map[string]any{"path": root, "expectedRootIdentity": identity,
		"reportLocationReason": true, "requireReadable": true}
	if code, result := post(endpoint, check); code != 200 || result["readable"] != true || result["identity"] != identity {
		t.Fatalf("expected readable bound directory: %d %+v", code, result)
	}
	info, err := os.Stat(root)
	if err != nil {
		t.Fatal(err)
	}
	mode := info.Mode().Perm()
	if err := os.Chmod(root, 0111); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.Chmod(root, mode) })
	if code, result := post(endpoint, check); code != 409 || result["code"] != "scan-location-access-denied" {
		t.Fatalf("expected a specific permission refusal: %d %+v", code, result)
	}
	if code, result := post(endpoint, map[string]any{"path": root}); code != 409 || result["code"] != "scan-location-unavailable" {
		t.Fatalf("expected the legacy diagnosis: %d %+v", code, result)
	}
	if code, result := post("/api/v1/storage/scans", map[string]any{
		"root": root, "expectedRootIdentity": identity, "full": true,
	}); code != 202 {
		t.Fatalf("unexpected bound scan admission: %d %+v", code, result)
	}
	deadline := time.Now().Add(5 * time.Second)
	for c.app.ScanState().Running && time.Now().Before(deadline) {
		time.Sleep(5 * time.Millisecond)
	}
	if state := c.app.ScanState(); state.Running || state.ErrorCode != "scan-location-access-denied" {
		t.Fatalf("scan lost its permission diagnosis: %+v", state)
	}
	if err := os.Chmod(root, mode); err != nil {
		t.Fatal(err)
	}
	if code, result := post(endpoint, check); code != 200 || result["readable"] != true || result["identity"] != identity {
		t.Fatalf("restored access lost the original identity: %d %+v", code, result)
	}
	if last, err := c.app.Last(); err != nil || last.Meta.ID != previous.Meta.ID || c.app.ScanState().Running {
		t.Fatalf("permission failure or recovery changed the last scan: %v", err)
	}
}

func TestOpenReviewKeepsItsTargetsWhenScanAccessIsDenied(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root can read directories regardless of their mode")
	}
	c, root := scanned(t)
	t.Cleanup(func() { <-c.app.BeginShutdown() })
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	identity, err := walk.CaptureScanRootIdentity(context.Background(), root)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := c.app.Scan(context.Background(), app.ScanOptions{Root: root, ExpectedRootIdentity: identity, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	target := filepath.Join(root, "a/note.txt")
	request, _ := json.Marshal(map[string]any{"source": "ui", "paths": []string{target}})
	code, plan := c.post("/api/v1/plans", "", true, string(request))
	if code != 200 || plan["approved"] != false {
		t.Fatalf("expected an unapproved review: %d %+v", code, plan)
	}
	review := "/api/v1/plans/" + plan["id"].(string)
	deny := func() {
		t.Helper()
		if err := os.Chmod(root, 0111); err != nil {
			t.Fatal(err)
		}
	}
	restore := func() {
		t.Helper()
		if err := os.Chmod(root, 0755); err != nil {
			t.Fatal(err)
		}
	}
	t.Cleanup(restore)
	deny()
	if code, response := c.post(review+"/approve", "", true, ""); code != 409 || response["code"] != "scan-location-access-denied" {
		t.Fatalf("failed approval lost its permission diagnosis: %d %+v", code, response)
	}
	persisted, err := c.app.GetPlan(plan["id"].(string))
	if err != nil || persisted.Approved || len(persisted.Items) != 1 || persisted.Items[0].Path != target {
		t.Fatalf("refusal changed the pending review: %+v %v", persisted, err)
	}
	restore()
	if code, response := c.post(review+"/approve", "", true, ""); code != 200 || response["approved"] != true {
		t.Fatalf("approval after read access returned failed: %d %+v", code, response)
	}
	deny()
	if code, response := c.post(review+"/execute", "", true, ""); code != 409 || response["code"] != "scan-location-access-denied" {
		t.Fatalf("execution after permission loss reported %d %+v", code, response)
	}
	restore()
	if data, err := os.ReadFile(target); err != nil || len(data) != 100 {
		t.Fatalf("permission refusal changed the file: %d bytes, %v", len(data), err)
	}
	if operations, err := c.app.Ops(10); err != nil || len(operations) != 0 {
		t.Fatalf("permission refusal recorded operations: %+v %v", operations, err)
	}
}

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

func TestStorageSelectionRequiresExplicitCaptureForRemount(t *testing.T) {
	c, root := scanned(t)
	t.Cleanup(func() { <-c.app.BeginShutdown() })
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	post := func(identity, object string, report, accept bool) (int, map[string]any) {
		body, _ := json.Marshal(map[string]any{
			"path": root, "expectedRootIdentity": identity, "expectedObjectIdentity": object,
			"reportLocationReason": report, "acceptRemountedRoot": accept,
		})
		return c.post("/api/v1/storage/selection", "", true, string(body))
	}
	code, selected := post("", "", false, false)
	actual, ok := selected["identity"].(string)
	parts := strings.Split(actual, ":")
	if code != 200 || !ok || len(parts) != 5 {
		t.Fatalf("initial selection: %d %+v", code, selected)
	}
	parts[1] += "0"
	oldDevice := strings.Join(parts, ":")
	parts[4] = strings.Repeat("0", 32)
	otherVolume := strings.Join(parts, ":")
	for _, test := range []struct {
		name, rootIdentity, object, reason string
		report, accept                     bool
		status                             int
	}{
		{"strict old client", oldDevice, "", "scan-location-changed", false, false, 409},
		{"metadata recheck", oldDevice, "", "scan-location-remounted", true, false, 409},
		{"explicit fresh capture", oldDevice, "", "", true, true, 200},
		{"other volume", otherVolume, "", "scan-location-changed", true, true, 409},
		{"stale object", oldDevice, "earlier-object", "scan-location-changed", true, true, 409},
	} {
		t.Run(test.name, func(t *testing.T) {
			code, response := post(test.rootIdentity, test.object, test.report, test.accept)
			if code != test.status || code == 200 && response["identity"] != actual ||
				code == 409 && response["code"] != test.reason || c.app.ScanState().Running {
				t.Fatalf("unexpected selection result: %d %+v", code, response)
			}
		})
	}
}
