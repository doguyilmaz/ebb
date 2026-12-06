//go:build darwin && cgo

package server

import (
	"bytes"
	"context"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestAbsentAppInspectionHTTPLocalOwnerFreshReviewTrashAndUndo(t *testing.T) {
	c := newClient(t)
	t.Cleanup(func() { <-c.app.BeginShutdown() })
	c.app.Env.(*sys.Fake).ApplicationLocationsFn = func(context.Context, string) ([]string, error) { return []string{}, nil }
	path := filepath.Join(c.app.Env.Home(), "Applications/Studio.app")
	if err := os.MkdirAll(filepath.Join(path, "Contents"), 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(path, "Contents/Info.plist"), []byte(`<plist><dict><key>CFBundleIdentifier</key><string>org.example.Studio</string><key>CFBundleName</key><string>Studio</string></dict></plist>`), 0o600); err != nil {
		t.Fatal(err)
	}
	data := filepath.Join(c.app.Env.Home(), "Library/Preferences/org.example.Studio.plist")
	if err := os.MkdirAll(filepath.Dir(data), 0o700); err != nil {
		t.Fatal(err)
	}
	expected := bytes.Repeat([]byte{0x36}, 1024)
	if err := os.WriteFile(data, expected, 0o600); err != nil {
		t.Fatal(err)
	}
	paired := pairedToken(t, c)
	id := strings.Repeat("4", 32)
	var presence api.AppPresenceState
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/apps/presence", "secret", api.AppPresenceRequest{ID: id}, &presence); code != 200 {
		t.Fatal("start", code)
	}
	trash := filepath.Join(c.app.Env.Home(), ".Trash")
	if err := os.MkdirAll(trash, 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(path, filepath.Join(trash, filepath.Base(path))); err != nil {
		t.Fatal(err)
	}
	base := "/api/v1/apps/presence/" + id
	if code := appInspectionHTTP(t, c, "POST", base+"/refresh", "secret", nil, &presence); code != 200 || len(presence.Candidates) != 1 {
		t.Fatalf("observe: %d %+v", code, presence)
	}
	selection := api.AppPresenceSelection{Session: id, Candidate: presence.Candidates[0].ID}
	request := api.AppInspectionRequest{ID: strings.Repeat("5", 32), Presence: &selection}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/apps/inspections", paired, request, nil); code != 403 {
		t.Fatal("paired intake", code)
	}
	forged := request
	forged.Presence = &api.AppPresenceSelection{Session: id, Candidate: strings.Repeat("6", 32)}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/apps/inspections", "secret", forged, nil); code != 410 {
		t.Fatal("forged candidate", code)
	}
	var state api.AppInspectionState
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/apps/inspections", "secret", request, &state); code != 202 || state.Path != path {
		t.Fatalf("fresh intake: %d %+v", code, state)
	}
	inspection := "/api/v1/apps/inspections/" + request.ID
	if code := appInspectionHTTP(t, c, "GET", inspection+"?wait=1", "secret", nil, &state); code != 200 || state.State != "ready" || state.Report == nil || !state.Report.ApplicationMissing {
		t.Fatalf("absent report: %d %+v", code, state)
	}
	paths := []string{data}
	var plan clean.Plan
	review := clean.Request{App: path, AppInspection: request.ID, AppPaths: &paths, Source: "native-apps"}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/plans", paired, review, nil); code != 403 {
		t.Fatal("paired plan", code)
	}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/plans", "secret", review, &plan); code != 200 || !plan.NeedsApproval || len(plan.Items) != 1 {
		t.Fatalf("plan: %d %+v", code, plan)
	}
	planBase := "/api/v1/plans/" + plan.ID
	if code := appInspectionHTTP(t, c, "POST", planBase+"/execute", "secret", nil, nil); code != 409 {
		t.Fatal("approval bypass", code)
	}
	if code := appInspectionHTTP(t, c, "POST", planBase+"/approve", "secret", nil, nil); code != 200 {
		t.Fatal("approve", code)
	}
	var result clean.Result
	if code := appInspectionHTTP(t, c, "POST", planBase+"/execute", "secret", nil, &result); code != 200 || result.Done != 1 || len(result.Ops) != 1 {
		t.Fatalf("execute: %d %+v", code, result)
	}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/ops/"+result.Ops[0].ID+"/undo", "secret", nil, nil); code != 204 {
		t.Fatal("Undo", code)
	}
	if actual, err := os.ReadFile(data); err != nil || !bytes.Equal(actual, expected) {
		t.Fatal("exact Undo failed", err)
	}
	if code := appInspectionHTTP(t, c, "DELETE", base+"/candidates/"+selection.Candidate, "secret", nil, nil); code != 200 {
		t.Fatal("dismiss", code)
	}
	request.ID = strings.Repeat("7", 32)
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/apps/inspections", "secret", request, nil); code != 410 {
		t.Fatal("dismissed candidate intake", code)
	}
	var health api.Health
	if code, _ := c.get("/api/v1/health", &health); code != 200 || !slices.Contains(health.Capabilities, "app-observation-review-v1") {
		t.Fatal("missing native review capability")
	}
}
