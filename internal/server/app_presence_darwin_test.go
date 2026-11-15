package server

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
)

func TestAppPresenceHTTPLocalOwnershipAndNoPrivateStreamPayload(t *testing.T) {
	c := newClient(t)
	t.Cleanup(func() { <-c.app.BeginShutdown() })
	path := filepath.Join(c.app.Env.Home(), "Applications/Studio.app")
	if err := os.MkdirAll(filepath.Join(path, "Contents"), 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(path, "Contents/Info.plist"), []byte(`<plist><dict><key>CFBundleIdentifier</key><string>org.example.Studio</string><key>CFBundleName</key><string>Studio</string></dict></plist>`), 0o600); err != nil {
		t.Fatal(err)
	}
	id := strings.Repeat("3", 32)
	paired := pairedToken(t, c)
	request := api.AppPresenceRequest{ID: id}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/apps/presence", paired, request, nil); code != 403 {
		t.Fatalf("paired start: %d", code)
	}
	events := c.s.hub.subscribe()
	defer c.s.hub.unsubscribe(events)
	var state api.AppPresenceState
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/apps/presence", "secret", request, &state); code != 200 || state.State != "watching" || state.Checked == nil {
		t.Fatalf("start: %d %+v", code, state)
	}
	if err := os.Rename(path, filepath.Join(t.TempDir(), "Studio.app")); err != nil {
		t.Fatal(err)
	}
	base := "/api/v1/apps/presence/" + id
	if code := appInspectionHTTP(t, c, "POST", base+"/refresh", "secret", nil, &state); code != 200 || len(state.Candidates) != 1 {
		t.Fatalf("refresh: %d %+v", code, state)
	}
	candidate := state.Candidates[0].ID
	selection := []string{filepath.Join(c.app.Env.Home(), "Library/Preferences/org.example.Studio.plist")}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/plans", "secret", clean.Request{App: path, AppInspection: candidate, AppPaths: &selection}, nil); code != 410 {
		t.Fatal("presence handle became a measured inspection context", code)
	}
	for _, route := range []struct{ method, suffix string }{{"GET", ""}, {"POST", "/refresh"}, {"POST", "/keepalive"}, {"DELETE", "/candidates/" + candidate}, {"DELETE", ""}} {
		if code := appInspectionHTTP(t, c, route.method, base+route.suffix, paired, nil, nil); code != 403 {
			t.Fatalf("paired %s %s: %d", route.method, route.suffix, code)
		}
	}
	select {
	case event := <-events:
		t.Fatalf("private observation entered shared stream: %s", event.name)
	default:
	}
	if code := appInspectionHTTP(t, c, "POST", base+"/keepalive", "secret", nil, &state); code != 200 || state.Candidates[0].ID != candidate {
		t.Fatal("keepalive discarded pending observation", code)
	}
	if code := appInspectionHTTP(t, c, "DELETE", base+"/candidates/"+candidate, "secret", nil, &state); code != 200 || len(state.Candidates) != 0 {
		t.Fatal("dismiss failed", code)
	}
	if code := appInspectionHTTP(t, c, "DELETE", base, "secret", nil, nil); code != 204 {
		t.Fatal("stop failed", code)
	}
	if code := appInspectionHTTP(t, c, "GET", base, "secret", nil, nil); code != 410 {
		t.Fatal("stopped session remained reachable", code)
	}
	if code := appInspectionHTTP(t, c, "POST", "/api/v1/apps/presence", "secret", request, nil); code != 410 {
		t.Fatal("late start escaped cancellation", code)
	}
}
