package server

import (
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/dupes"
)

func TestFolderDuplicateHTTPReviewRequiresLocalOwnerApprovalAndKeepsExactCopy(t *testing.T) {
	c := newClient(t)
	t.Cleanup(func() { <-c.app.BeginShutdown() })
	var health api.Health
	if code, _ := c.get("/api/v1/health", &health); code != 200 || !slices.Contains(health.Capabilities, "independent-folder-duplicate-removal-v1") {
		t.Fatalf("missing private review capability: %d %+v", code, health)
	}
	root := filepath.Join(c.app.Env.Home(), "Documents")
	if err := os.MkdirAll(root, 0700); err != nil {
		t.Fatal(err)
	}
	keep, extra, left := filepath.Join(root, "keep.pdf"), filepath.Join(root, "extra.pdf"), filepath.Join(root, "left.pdf")
	for _, path := range []string{keep, extra, left} {
		if err := os.WriteFile(path, make([]byte, 2<<20), 0600); err != nil {
			t.Fatal(err)
		}
	}
	id := strings.Repeat("9", 32)
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/duplicates/folders", "secret", api.FolderDuplicatesRequest{ID: id, Path: root}, nil); code != 202 {
		t.Fatal("search admission", code)
	}
	var ready api.FolderDuplicatesState
	if code := appInspectionHTTP(t, c, "GET", "/api/v1/duplicates/folders/"+id+"?wait=1", "secret", nil, &ready); code != 200 || ready.Result == nil {
		t.Fatalf("result: %d %+v", code, ready)
	}
	paired := pairedToken(t, c)
	request := clean.Request{FolderSearch: id, Duplicates: &clean.DuplicateSelection{
		ResultTime: ready.Result.Time, CopyGroups: &[]dupes.ReviewMatch{{KeepPath: keep, TargetPaths: []string{extra}}},
	}, Source: "mcp"}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/plans", paired, request, nil); code != 403 {
		t.Fatal("paired result acquired review", code)
	}
	var plan clean.Plan
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/plans", "secret", request, &plan); code != 200 ||
		len(plan.Items) != 1 || plan.Items[0].Path != extra || !plan.NeedsApproval ||
		plan.Items[0].DuplicateKeeperPath != keep ||
		!slices.Equal(plan.DuplicateKeepPaths, []string{keep, left}) || plan.ScanLocation != nil || plan.FolderLocation != root {
		t.Fatalf("review: %d %+v", code, plan)
	}
	if len(c.app.Pending()) != 0 {
		t.Fatal("private review entered paired queue")
	}
	base := "/api/v1/plans/" + plan.ID
	var recorded clean.Plan
	if code := appInspectionHTTP(t, c, "GET", base, "secret", nil, &recorded); code != 200 ||
		len(recorded.Items) != 1 || recorded.Items[0].DuplicateKeeperPath != keep {
		t.Fatalf("reopened review lost its keeper: %d %+v", code, recorded)
	}
	for _, route := range []struct{ method, suffix string }{{"GET", ""}, {"POST", "/approve"}, {"POST", "/execute"}} {
		if code := appInspectionHTTP(t, c, route.method, base+route.suffix, paired, nil, nil); code != 403 {
			t.Fatalf("paired private %s: %d", route.suffix, code)
		}
	}
	if code := appInspectionHTTP(t, c, "POST", base+"/execute", "secret", nil, nil); code != 409 {
		t.Fatal("approval bypass", code)
	}
	if code := appInspectionHTTP(t, c, "POST", base+"/approve", "secret", nil, nil); code != 200 {
		t.Fatal("approve", code)
	}
	var result clean.Result
	if code := appInspectionHTTP(t, c, "POST", base+"/execute", "secret", nil, &result); code != 200 || result.Done != 1 || len(result.Ops) != 1 || result.Ops[0].TrashURL == "" {
		t.Fatalf("execute: %d %+v", code, result)
	}
	var locations clean.DuplicateReviewLocations
	recordPath := "/api/v1/ops/duplicate-review?plan=" + plan.ID
	if code := appInspectionHTTP(t, c, "GET", recordPath, "secret", nil, &locations); code != 200 ||
		locations.PlanID != plan.ID || !slices.Equal(locations.Paths, []string{keep, left}) {
		t.Fatalf("recorded locations: %d %+v", code, locations)
	}
	if code := appInspectionHTTP(t, c, "GET", recordPath, paired, nil, nil); code != 403 {
		t.Fatalf("paired client could access retained paths: %d", code)
	}
	if _, err := os.Stat(keep); err != nil {
		t.Fatal("keeper removed", err)
	}
	if _, err := os.Stat(left); err != nil {
		t.Fatal("unselected copy removed", err)
	}
	if _, err := os.Lstat(extra); !os.IsNotExist(err) {
		t.Fatal("extra remains", err)
	}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/plans", "secret", request, nil); code != 410 {
		t.Fatal("stale search produced another review", code)
	}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/ops/"+result.Ops[0].ID+"/undo", "secret", nil, nil); code != 204 {
		t.Fatal("restore", code)
	}
	if data, err := os.ReadFile(extra); err != nil || len(data) != 2<<20 || slices.ContainsFunc(data, func(b byte) bool { return b != 0 }) {
		t.Fatal("restored content changed", err)
	}
	if code, _ := c.get("/api/v1/volume", nil); code != 409 {
		t.Fatal("private flow manufactured scan", code)
	}
}
