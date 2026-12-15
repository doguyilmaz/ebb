package server

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func (c *client) get(path string, out any) (int, string) {
	c.t.Helper()
	r, _ := http.NewRequest("GET", c.srv.URL+path, nil)
	r.Header.Set("Authorization", "Bearer secret")
	resp, err := http.DefaultClient.Do(r)
	if err != nil {
		c.t.Fatal(err)
	}
	defer resp.Body.Close()
	raw, _ := io.ReadAll(resp.Body)
	if out != nil {
		_ = json.Unmarshal(raw, out)
	}
	return resp.StatusCode, string(raw) + " " + resp.Header.Get("Content-Type")
}

func scanned(t *testing.T) (*client, string) {
	c := newClient(t)
	root := filepath.Join(c.app.Env.Home(), "data")
	write := func(p string, n int) {
		os.MkdirAll(filepath.Dir(p), 0o755)
		os.WriteFile(p, make([]byte, n), 0o644)
	}
	write(filepath.Join(root, "a", "big.bin"), 3<<20)
	write(filepath.Join(root, "a", "note.txt"), 100)
	write(filepath.Join(root, "b", "c.bin"), 2<<20)
	if _, err := c.app.Scan(context.Background(), app.ScanOptions{Root: root}, nil); err != nil {
		t.Fatal(err)
	}
	return c, root
}

func TestNeverScanned409(t *testing.T) {
	c := newClient(t)
	var e api.Error
	if status, _ := c.get("/api/v1/volume", &e); status != 409 || e.Code != "never-scanned" {
		t.Fatalf("%d %+v", status, e)
	}
}

func TestStatus(t *testing.T) {
	c, root := scanned(t)
	var st api.Status
	if status, _ := c.get("/api/v1/status", &st); status != 200 || st.Last == nil || st.Last.Root != root || !st.Sandboxed || st.Scan.Running {
		t.Fatalf("%d %+v", status, st)
	}
}

func TestTreeSliceDefaults(t *testing.T) {
	c, root := scanned(t)
	var s api.SliceResponse
	if status, body := c.get("/api/v1/tree", &s); status != 200 || s.Path != root || s.Root == nil || len(s.Root.Children) != 2 {
		t.Fatalf("%d %s", status, body)
	}
	if status, _ := c.get("/api/v1/tree?path="+url.QueryEscape(root+"/a")+"&depth=1&maxNodes=5", &s); status != 200 || s.Root.Name != "a" {
		t.Fatalf("%d %+v", status, s)
	}
}

func TestPathOutsideRootRejected(t *testing.T) {
	c, root := scanned(t)
	for _, p := range []string{"/etc/passwd", root + "/../../etc", root + "/a\x00/b", "relative/x"} {
		var e api.Error
		if status, _ := c.get("/api/v1/children?path="+url.QueryEscape(p), &e); status != 400 || e.Code != "outside-root" {
			t.Fatalf("%q: %d %+v", p, status, e)
		}
	}
}

func TestChildrenListsSmallFiles(t *testing.T) {
	c, root := scanned(t)
	var ch api.ChildrenResponse
	if status, body := c.get("/api/v1/children?small=1&path="+url.QueryEscape(root+"/a"), &ch); status != 200 || len(ch.Items) != 1 || len(ch.Small) != 1 || ch.Small[0].Name != "note.txt" {
		t.Fatalf("%d %s", status, body)
	}
	if ch.Items[0].Name != "big.bin" || ch.Items[0].Kind != "file" {
		t.Fatalf("%+v", ch.Items)
	}
	folder := filepath.Join(root, "a")
	if err := os.Rename(folder, filepath.Join(root, "Offline fixture")); err != nil {
		t.Fatal(err)
	}
	query := "?path=" + url.QueryEscape(folder)
	for _, path := range []string{"/api/v1/children" + query + "&small=1", "/api/v1/directory" + query} {
		var unavailable api.Error
		if status, body := c.get(path, &unavailable); status != 409 || unavailable.Code != "scan-location-unavailable" {
			t.Fatalf("%d %s", status, body)
		}
	}
	var recorded api.ChildrenResponse
	if status, body := c.get("/api/v1/children"+query, &recorded); status != 200 || len(recorded.Items) != 1 || recorded.Items[0].Name != "big.bin" || len(recorded.Small) != 0 {
		t.Fatalf("%d %s", status, body)
	}
}

func TestSearchAndFindings(t *testing.T) {
	c, _ := scanned(t)
	var sr api.SearchResponse
	if status, _ := c.get("/api/v1/search?q=*.bin", &sr); status != 200 || len(sr.Items) != 2 {
		t.Fatalf("%d %+v", status, sr)
	}
	var fr api.FindingsResponse
	if status, body := c.get("/api/v1/findings", &fr); status != 200 || fr.Findings == nil {
		t.Fatalf("%d %s", status, body)
	}
}

func TestFindingReviewUsesTheDisplayedScan(t *testing.T) {
	c := newClient(t)
	root := c.app.Env.Home()
	for i := range c.app.Rules.Rules {
		rule := &c.app.Rules.Rules[i]
		if rule.ID == "dotcache" {
			rule.MinSize, rule.MinTarget = 1<<20, 1<<20
		}
	}
	writeCache := func(name string) string {
		t.Helper()
		path := filepath.Join(root, ".cache", name)
		if err := os.MkdirAll(path, 0700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(path, "fixture.bin"), make([]byte, 8<<20), 0600); err != nil {
			t.Fatal(err)
		}
		return path
	}
	read := func(count int) (string, api.FindingView) {
		t.Helper()
		latest, err := c.app.Scan(context.Background(), app.ScanOptions{Root: root, Full: true}, nil)
		if err != nil {
			t.Fatal(err)
		}
		var found api.FindingsResponse
		if status, _ := c.get("/api/v1/findings", &found); status != http.StatusOK || found.ScanID != latest.Meta.ID || found.ScanID == "" {
			t.Fatalf("findings have no matching scan ID: %d %s", status, found.ScanID)
		}
		for _, f := range found.Findings {
			if f.RuleID == "dotcache" && len(f.Targets) == count {
				return found.ScanID, f
			}
		}
		t.Fatalf("expected %d recorded cache targets: %+v", count, found.Findings)
		return "", api.FindingView{}
	}
	firstPath := writeCache("previous-cache")
	previous, previousFinding := read(1)
	secondPath := writeCache("new-cache")
	current, currentFinding := read(2)
	if previous == current || previousFinding.ID != currentFinding.ID {
		t.Fatalf("fixture must repeat a finding ID on two different scans: %q %q %q %q", previous, current, previousFinding.ID, currentFinding.ID)
	}
	prepare := func(scanID string) (int, map[string]any) {
		t.Helper()
		request, err := json.Marshal(api.PlanRequest{FindingIDs: []string{previousFinding.ID}, FindingScanID: scanID})
		if err != nil {
			t.Fatal(err)
		}
		return c.post("/api/v1/plans", "", true, string(request))
	}
	if status, response := prepare(previous); status != http.StatusConflict || response["code"] != "finding-scan-changed" {
		t.Fatalf("stale finding scope: %d %+v", status, response)
	}
	var reviews api.ReviewsResponse
	if status, body := c.get("/api/v1/reviews", &reviews); status != http.StatusOK || len(reviews.Reviews) != 0 {
		t.Fatalf("stale request registered a review: %d %s", status, body)
	}
	if status, response := prepare(current); status != http.StatusOK || response["id"] == nil {
		t.Fatalf("current finding scope: %d %+v", status, response)
	}
	if status, body := c.get("/api/v1/reviews", &reviews); status != http.StatusOK || len(reviews.Reviews) != 1 {
		t.Fatalf("current review was not registered: %d %s", status, body)
	}
	paths := map[string]bool{}
	for _, item := range reviews.Reviews[0].Plan.Items {
		paths[item.Path] = true
	}
	if len(paths) != 2 || !paths[firstPath] || !paths[secondPath] {
		t.Fatalf("review targets differ from the current finding: %+v", paths)
	}
}

func TestBrowseReviewUsesTheDisplayedScan(t *testing.T) {
	c, root := scanned(t)
	old, err := c.app.Last()
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(root, "a", "note.txt")
	updated := []byte("Current revision of the fixture")
	if err := os.WriteFile(path, updated, 0600); err != nil {
		t.Fatal(err)
	}
	current, err := c.app.Scan(context.Background(), app.ScanOptions{Root: root, Full: true}, nil)
	if err != nil || old.Meta.ID == current.Meta.ID {
		t.Fatalf("fixture requires a different scan ID for the same location: %v", err)
	}
	prepare := func(scanID string) (int, map[string]any) {
		t.Helper()
		req, err := json.Marshal(api.PlanRequest{Paths: []string{path}, PathScanID: scanID})
		if err != nil {
			t.Fatal(err)
		}
		return c.post("/api/v1/plans", "", true, string(req))
	}
	if status, response := prepare(old.Meta.ID); status != http.StatusConflict || response["code"] != "path-scan-changed" {
		t.Fatalf("old scan review: %d %+v", status, response)
	}
	var reviews api.ReviewsResponse
	if status, body := c.get("/api/v1/reviews", &reviews); status != http.StatusOK || len(reviews.Reviews) != 0 {
		t.Fatalf("old scan registered a review: %d %s", status, body)
	}
	for _, id := range []string{current.Meta.ID, ""} {
		if status, response := prepare(id); status != http.StatusOK || response["id"] == nil {
			t.Fatalf("current or legacy review: %d %+v", status, response)
		}
	}
	if status, body := c.get("/api/v1/reviews", &reviews); status != http.StatusOK || len(reviews.Reviews) != 2 {
		t.Fatalf("expected two reviews: %d %s", status, body)
	}
	for _, review := range reviews.Reviews {
		items := review.Plan.Items
		if len(items) != 1 || items[0].Path != path || items[0].Action.Kind != "trash" || items[0].Blocked != "" {
			t.Fatalf("unexpected review items: %+v", items)
		}
	}
	if data, err := os.ReadFile(path); string(data) != string(updated) || err != nil {
		t.Fatalf("review changed the file: %q %v", data, err)
	}
}

func TestShortScanPublishesBothEnumerationBoundaries(t *testing.T) {
	c, root := scanned(t)
	events := c.s.hub.subscribe()
	defer c.s.hub.unsubscribe(events)
	if err := c.s.StartScan(app.ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	deadline := time.After(10 * time.Second)
	var phases []string
	for {
		select {
		case e := <-events:
			switch e.name {
			case api.EventScanProgress:
				var p api.Progress
				if err := json.Unmarshal(e.data, &p); err != nil || p.EstimatedItems == 0 {
					t.Fatalf("missing progress estimate: %s", e.data)
				}
				if p.Phase != "" {
					phases = append(phases, p.Phase)
				}
			case api.EventScanDone:
				if strings.Join(phases, ",") != "reading-files,analyzing" {
					t.Fatalf("scan phases: %v", phases)
				}
				return
			}
		case <-deadline:
			t.Fatalf("scan did not finish after phases %v", phases)
		}
	}
}

func TestScanConflictAndBackgroundScan(t *testing.T) {
	c, root := scanned(t)
	code, out := c.post("/api/v1/scans", "", true, `{"root":"`+root+`"}`)
	if code != 202 {
		t.Fatalf("start: %d %v", code, out)
	}
	if code, out := c.post("/api/v1/scans", "", true, `{"root":"`+root+`"}`); code != 409 || out["code"] != "scan-running" {
		// The first scan may already be done on a fast machine; only a 409 or a fresh 202 are acceptable.
		if code != 202 {
			t.Fatalf("second start: %d %v", code, out)
		}
	}
	deadline := time.Now().Add(10 * time.Second)
	for {
		var st api.ScanState
		c.get("/api/v1/scans/current", &st)
		if !st.Running {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("background scan never finished")
		}
		time.Sleep(20 * time.Millisecond)
	}
}

func TestReportFormats(t *testing.T) {
	c, _ := scanned(t)
	for f, want := range map[string]string{"json": "application/json", "csv": "text/csv", "html": "text/html", "text": "text/plain"} {
		if status, body := c.get("/api/v1/report?format="+f, nil); status != 200 || !strings.Contains(body, want) {
			t.Fatalf("%s: %d %s", f, status, body[max(0, len(body)-80):])
		}
	}
	if status, _ := c.get("/api/v1/report?format=pdf", nil); status != 400 {
		t.Fatal("unknown format")
	}
}

func TestSettingsRoundTripAndValidation(t *testing.T) {
	c := newClient(t)
	if code, out := c.post("/api/v1/settings", "", true, `{"threads":4,"staleDays":45,"largeFile":"2GiB","protect":["~/Work/**"]}`); code != 200 || out["staleDays"] != float64(45) {
		t.Fatalf("%d %v", code, out)
	}
	var s api.Settings
	c.get("/api/v1/settings", &s)
	if s.Threads != 4 || s.LargeFile != "2GiB" || len(s.Protect) != 1 {
		t.Fatalf("%+v", s)
	}
	for _, bad := range []string{`{"threads":999}`, `{"staleDays":0}`, `{"largeFile":"lots"}`} {
		if code, _ := c.post("/api/v1/settings", "", true, bad); code != 400 {
			t.Fatalf("%s accepted: %d", bad, code)
		}
	}
}

func TestSettingsComparePreservesNewerProtection(t *testing.T) {
	c := newClient(t)
	var original api.Settings
	c.get("/api/v1/settings", &original)
	desired := original
	desired.Threads = 4
	if status, _ := c.post("/api/v1/settings", "", true, `{"protect":["~/Owned/**"]}`); status != 200 {
		t.Fatalf("protection save: %d", status)
	}
	save := func(expected, proposed api.Settings) (int, map[string]any) {
		body, err := json.Marshal(map[string]api.Settings{"expected": expected, "desired": proposed})
		if err != nil {
			t.Fatal(err)
		}
		return c.post("/api/v1/settings/compare", "", true, string(body))
	}
	if status, out := save(original, desired); status != 409 || out["code"] != "settings-changed" {
		t.Fatalf("stale draft accepted: %d %v", status, out)
	}
	var current api.Settings
	c.get("/api/v1/settings", &current)
	if current.Threads != original.Threads || len(current.Protect) != 1 || current.Protect[0] != "~/Owned/**" {
		t.Fatalf("stale save altered preferences: %+v", current)
	}
	desired.Protect = current.Protect
	if status, out := save(current, desired); status != 200 || out["threads"] != float64(4) {
		t.Fatalf("rebased draft failed: %d %v", status, out)
	}
	c.get("/api/v1/settings", &current)
	if current.Threads != 4 || len(current.Protect) != 1 || current.Protect[0] != "~/Owned/**" {
		t.Fatalf("rebased save lost protection: %+v", current)
	}
}

func TestFolderProtectionSaveReportsCleanupConflict(t *testing.T) {
	c := newClient(t)
	var original api.Settings
	c.get("/api/v1/settings", &original)
	desired := original
	desired.Protect = []string{"~/Owned/**"}
	body, err := json.Marshal(map[string]api.Settings{"expected": original, "desired": desired})
	if err != nil {
		t.Fatal(err)
	}
	lease, err := state.TryLease(filepath.Join(sys.StateDir(c.app.Env), "cleanup-protection.lock"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = lease.Close() })
	if status, out := c.post("/api/v1/settings/compare", "", true, string(body)); status != http.StatusConflict || out["code"] != "cleanup-protection-busy" {
		t.Fatalf("protection changed during cleanup: %d %v", status, out)
	}
	var current api.Settings
	c.get("/api/v1/settings", &current)
	if len(current.Protect) != 0 {
		t.Fatalf("busy save altered protection: %+v", current)
	}
	if err := lease.Close(); err != nil {
		t.Fatal(err)
	}
	if status, out := c.post("/api/v1/settings/compare", "", true, string(body)); status != http.StatusOK {
		t.Fatalf("protection could not be saved after cleanup: %d %v", status, out)
	}
}

func TestProtectionChangePublishesOnlyAfterSavingRules(t *testing.T) {
	c := newClient(t)
	events := c.s.hub.subscribe()
	defer c.s.hub.unsubscribe(events)
	var original api.Settings
	c.get("/api/v1/settings", &original)
	if status, _ := c.post("/api/v1/settings", "", true, `{"threads":4}`); status != http.StatusOK {
		t.Fatalf("ordinary settings update failed: %d", status)
	}
	if status, _ := c.post("/api/v1/settings", "", true, `{"protect":["~/Owned/**"]}`); status != http.StatusOK {
		t.Fatalf("folder rule update failed: %d", status)
	}
	if status, _ := c.post("/api/v1/settings", "", true, `{"protect":["~/Owned/**"]}`); status != http.StatusOK {
		t.Fatalf("idempotent update failed: %d", status)
	}
	select {
	case e := <-events:
		if e.name != api.EventProtectionChanged || string(e.data) != "{}" {
			t.Fatalf("unexpected event: %+v", e)
		}
	default:
		t.Fatal("no notification for saved protection")
	}
	select {
	case e := <-events:
		t.Fatalf("spurious notification: %+v", e)
	default:
	}
	var current api.Settings
	c.get("/api/v1/settings", &current)
	proposed := current
	proposed.Protect = []string{}
	body, err := json.Marshal(map[string]api.Settings{"expected": current, "desired": proposed})
	if err != nil {
		t.Fatal(err)
	}
	if status, _ := c.post("/api/v1/settings/compare", "", true, string(body)); status != http.StatusOK {
		t.Fatalf("comparison update failed: %d", status)
	}
	select {
	case e := <-events:
		if e.name != api.EventProtectionChanged {
			t.Fatalf("unexpected event: %+v", e)
		}
	default:
		t.Fatal("no notification for removal of protection")
	}
}

func TestStopScanRoute(t *testing.T) {
	c, root := scanned(t)
	auth := map[string]string{"Authorization": "Bearer secret"}
	if resp := c.req("DELETE", "/api/v1/scans/current", auth); resp.StatusCode != 409 {
		t.Fatalf("stop with nothing running: %d", resp.StatusCode)
	}
	if code, out := c.post("/api/v1/scans", "", true, `{"root":"`+root+`"}`); code != 202 {
		t.Fatalf("start: %d %v", code, out)
	}
	// A small fixture may finish first; then there is nothing left to stop.
	if resp := c.req("DELETE", "/api/v1/scans/current", auth); resp.StatusCode != 202 && resp.StatusCode != 409 {
		t.Fatalf("stop: %d", resp.StatusCode)
	}
}

func TestDaemonRoutes(t *testing.T) {
	c := newClient(t)
	var st api.Daemon
	if code, raw := c.get("/api/v1/daemon", &st); code != 200 || !st.Supported || st.Installed || st.Running {
		t.Fatalf("%d %s", code, raw)
	}
	// The test binary lives in a temp folder; a service must never point at it.
	if code, out := c.post("/api/v1/daemon/install", "", true, ""); code != 400 || !strings.Contains(out["error"].(string), "temporary") {
		t.Fatalf("install: %d %v", code, out)
	}
	tok := pairedToken(t, c)
	r, _ := http.NewRequest("POST", c.srv.URL+"/api/v1/daemon/uninstall", nil)
	r.Header.Set("Authorization", "Bearer "+tok)
	r.Header.Set("Origin", hosted)
	if resp, err := http.DefaultClient.Do(r); err != nil || resp.StatusCode != 403 {
		t.Fatalf("a paired page may not manage the service: %v %v", resp, err)
	}
}

func TestPendingPlansWaitForThePerson(t *testing.T) {
	c, root := scanned(t)
	path := filepath.Join(root, "a", "big.bin")
	code, p := c.post("/api/v1/plans", "", true, `{"paths":["`+path+`"],"source":"mcp"}`)
	if code != 200 || p["needsApproval"] != true {
		t.Fatalf("%d %v", code, p)
	}
	c.post("/api/v1/plans", "", true, `{"paths":["`+path+`"]}`)
	var pending api.PendingPlans
	if code, raw := c.get("/api/v1/plans", &pending); code != 200 || len(pending.Plans) != 1 || pending.Plans[0].ID != p["id"] {
		t.Fatalf("only the agent's plan waits in the window: %d %s", code, raw)
	}
	c.post("/api/v1/plans/"+p["id"].(string)+"/approve", "", true, "")
	if c.get("/api/v1/plans", &pending); len(pending.Plans) != 0 {
		t.Fatalf("approved plans stop waiting: %+v", pending)
	}
	if _, err := os.Stat(path); err != nil {
		t.Fatal("approving touches nothing")
	}
}

func TestFileKindsApplyBeforeLimitInsideScannedFolder(t *testing.T) {
	c, root := scanned(t)
	files := map[string]string{"archives": "backup.tar.GZ", "installers": "Setup.dmg", "photos": "IMG.HEIC", "videos": "video.mov", "pdf": "design.PDF"}
	folder := filepath.Join(root, "a")
	for _, name := range files {
		if err := os.WriteFile(filepath.Join(folder, name), make([]byte, 1500<<10), 0600); err != nil {
			t.Fatal(err)
		}
	}
	if err := os.WriteFile(filepath.Join(root, "outside.zip"), make([]byte, 4<<20), 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := c.app.Scan(context.Background(), app.ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	query := "/api/v1/files?limit=1&path=" + url.QueryEscape(folder) + "&kind="
	for kind, name := range files {
		var response api.FilesResponse
		if code, body := c.get(query+kind, &response); code != 200 || len(response.Items) != 1 || response.Items[0].Name != name {
			t.Fatalf("%s: %d %s", kind, code, body)
		}
	}
	if code, _ := c.get(query+"other", nil); code != 400 {
		t.Fatalf("unknown type: %d", code)
	}
}
