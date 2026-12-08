package server

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
)

func appInspectionHTTP(t *testing.T, c *client, method, path, token string, body any, out any) int {
	t.Helper()
	data, err := json.Marshal(body)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	r, err := http.NewRequestWithContext(ctx, method, c.srv.URL+path, bytes.NewReader(data))
	if err != nil {
		t.Fatal(err)
	}
	r.Header.Set("Authorization", "Bearer "+token)
	r.Header.Set("Content-Type", "application/json")
	response, err := http.DefaultClient.Do(r)
	if err != nil {
		t.Fatal(err)
	}
	defer response.Body.Close()
	raw, err := io.ReadAll(response.Body)
	if err != nil {
		t.Fatal(err)
	}
	if out != nil {
		if err := json.Unmarshal(raw, out); err != nil {
			t.Fatalf("response %d: %s (%v)", response.StatusCode, raw, err)
		}
	}
	return response.StatusCode
}

func TestAppInspectionHTTPResetNeedsNoScanAndRetainsLocalOwnership(t *testing.T) {
	c := newClient(t)
	t.Cleanup(func() { <-c.app.BeginShutdown() })
	path := filepath.Join(c.app.Env.Home(), "Applications/Notely.app")
	if err := os.MkdirAll(filepath.Join(path, "Contents"), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(path, "Contents/Info.plist"), []byte(`<plist><dict><key>CFBundleIdentifier</key><string>com.example.Notely</string><key>CFBundleName</key><string>Notely</string><key>CFBundleExecutable</key><string>Notely</string></dict></plist>`), 0600); err != nil {
		t.Fatal(err)
	}
	data := filepath.Join(c.app.Env.Home(), "Library/Preferences/com.example.Notely.plist")
	if err := os.MkdirAll(filepath.Dir(data), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(data, []byte("preferences"), 0600); err != nil {
		t.Fatal(err)
	}
	paired := pairedToken(t, c)
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/apps/catalogue", paired, api.AppCatalogueRequest{}, nil); code != 403 {
		t.Fatalf("paired catalogue: %d", code)
	}
	var catalogue struct {
		Apps []struct {
			Path string `json:"path"`
		} `json:"apps"`
	}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/apps/catalogue", "secret", api.AppCatalogueRequest{}, &catalogue); code != 200 || len(catalogue.Apps) != 1 || catalogue.Apps[0].Path != path {
		t.Fatalf("live catalogue: %d %+v", code, catalogue)
	}
	id := strings.Repeat("1", 32)
	request := api.AppInspectionRequest{ID: id, Path: path}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/apps/inspections", paired, request, nil); code != 403 {
		t.Fatalf("paired inspection: %d", code)
	}
	var state api.AppInspectionState
	events := c.s.hub.subscribe()
	defer c.s.hub.unsubscribe(events)
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/apps/inspections", "secret", request, &state); code != 202 || state.CheckedAt != nil {
		t.Fatalf("start: %d %+v", code, state)
	}
	if code := appInspectionHTTP(t, c, "GET", "/api/v1/apps/inspections/"+id+"?wait=1", "secret", nil, &state); code != 200 || state.State != "ready" || state.Report == nil {
		t.Fatalf("wait: %d %+v", code, state)
	}
	if state.CheckedAt == nil || state.CheckedAt.Before(state.Created) || !state.CheckedAt.Before(state.Expires) {
		t.Fatalf("invalid completion time for ready result: %+v", state)
	}
	var reread api.AppInspectionState
	if code := appInspectionHTTP(t, c, "GET", "/api/v1/apps/inspections/"+id, "secret", nil, &reread); code != 200 || reread.CheckedAt == nil || !reread.CheckedAt.Equal(*state.CheckedAt) {
		t.Fatalf("reading the same check changed its completion time: %d %+v", code, reread)
	}
	select {
	case event := <-events:
		if event.name != api.EventAppInspectionChanged || string(event.data) != "{}" {
			t.Fatalf("private inspection state entered the shared stream: event %s, %d payload bytes", event.name, len(event.data))
		}
	case <-time.After(5 * time.Second):
		t.Fatal("inspection completion event missing")
	}
	paths := []string{data}
	selection := clean.Request{App: path, AppInspection: id, AppPaths: &paths, Source: "mcp"}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/plans", paired, selection, nil); code != 403 {
		t.Fatalf("paired inspection plan: %d", code)
	}
	var plan clean.Plan
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/plans", "secret", selection, &plan); code != 200 || !plan.NeedsApproval {
		t.Fatalf("plan: %d %+v", code, plan)
	}
	if len(c.app.Pending()) != 0 {
		t.Fatal("private app review leaked into paired pending list")
	}
	for _, route := range []struct{ method, suffix string }{{"GET", ""}, {"POST", "/approve"}, {"POST", "/execute"}} {
		if code := appInspectionHTTP(t, c, route.method, "/api/v1/plans/"+plan.ID+route.suffix, paired, nil, nil); code != 403 {
			t.Fatalf("paired private review %s: %d", route.suffix, code)
		}
	}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/plans/"+plan.ID+"/approve", "secret", nil, nil); code != 200 {
		t.Fatalf("approve: %d", code)
	}
	var result clean.Result
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/plans/"+plan.ID+"/execute", "secret", nil, &result); code != 200 || result.Done != 1 {
		t.Fatalf("execute: %d %+v", code, result)
	}
	if _, err := os.Stat(path); err != nil {
		t.Fatal("reset removed app", err)
	}
	if _, err := os.Stat(data); !os.IsNotExist(err) {
		t.Fatal("reset data remains", err)
	}
	if len(result.Ops) != 1 || result.Ops[0].TrashURL == "" {
		t.Fatalf("receipt: %+v", result)
	}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/ops/"+result.Ops[0].ID+"/undo", "secret", nil, nil); code != 204 {
		t.Fatalf("undo: %d", code)
	}
	if _, err := os.Stat(data); err != nil {
		t.Fatal("undo lost reset data", err)
	}
	if code, _ := c.get("/api/v1/volume", nil); code != 409 {
		t.Fatalf("private app flow created global scan: %d", code)
	}
}
