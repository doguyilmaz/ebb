package server

import (
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
)

func TestImageCatalogHTTPPrivatePagedChecksAndRetirement(t *testing.T) {
	c := newClient(t)
	t.Cleanup(func() { <-c.app.BeginShutdown() })
	var health api.Health
	if code, _ := c.get("/api/v1/health", &health); code != 200 || !slices.Contains(health.Capabilities, "image-candidate-catalog-v1") {
		t.Fatal("missing catalog capability")
	}
	root := filepath.Join(c.app.Env.Home(), "Pictures")
	if err := os.MkdirAll(root, 0700); err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{"a.png", "b.png"} {
		if err := os.WriteFile(filepath.Join(root, name), []byte("candidate metadata only"), 0600); err != nil {
			t.Fatal(err)
		}
	}
	if err := os.WriteFile(filepath.Join(root, "empty.png"), nil, 0600); err != nil {
		t.Fatal(err)
	}
	id := strings.Repeat("e", 32)
	base := "/api/v1/duplicates/images"
	owner := base + "/" + id
	req := api.ImageCatalogRequest{ID: id, Path: root}
	for _, token := range []string{"wrong", pairedToken(t, c)} {
		want := 403
		if token == "wrong" {
			want = 401
		}
		for _, route := range []struct{ method, path string }{{"POST", base}, {"GET", owner}, {"DELETE", owner}, {"GET", owner + "/entries"}, {"POST", owner + "/check"}} {
			if code := appInspectionHTTP(t, c, route.method, route.path, token, req, nil); code != want {
				t.Fatalf("private route %s: %d", route.path, code)
			}
		}
	}
	events := c.s.hub.subscribe()
	defer c.s.hub.unsubscribe(events)
	if code := appInspectionHTTP(t, c, "POST", base, "secret", req, nil); code != 202 {
		t.Fatal("start", code)
	}
	var ready api.ImageCatalogState
	if code := appInspectionHTTP(t, c, "GET", owner+"?wait=1", "secret", nil, &ready); code != 200 || ready.State != "ready" || ready.Summary == nil || ready.Summary.Candidates != 2 || ready.Summary.Skipped != 1 {
		t.Fatalf("ready %d %+v", code, ready)
	}
	for offset := 0; offset < 2; offset++ {
		var page api.ImageCatalogPage
		suffix := "?offset=0&limit=1"
		if offset == 1 {
			suffix = "?offset=1&limit=1"
		}
		if code := appInspectionHTTP(t, c, "GET", owner+"/entries"+suffix, "secret", nil, &page); code != 200 || page.ID != id || page.Page.Offset != offset || page.Page.Summary.Candidates != 2 || len(page.Page.Candidates) != 1 {
			t.Fatal("page", code, page)
		}
		if offset == 0 && (len(page.Page.Skipped) != 1 || page.Page.Skipped[0].Reason != "empty") {
			t.Fatal("skip report missing")
		}
	}
	for _, query := range []string{"?offset=-1", "?limit=257", "?limit=abc", "?offset=3"} {
		if code := appInspectionHTTP(t, c, "GET", owner+"/entries"+query, "secret", nil, nil); code != 400 {
			t.Fatal("invalid page", code)
		}
	}
	path := filepath.Join(root, "a.png")
	var checked api.ImageCatalogCheck
	checkRequest := api.ImageCatalogCheckRequest{Paths: []string{path}}
	if code := appInspectionHTTP(t, c, "POST", owner+"/check", "secret", checkRequest, &checked); code != 200 || checked.ID != id || checked.Root != root || len(checked.Candidates) != 1 || checked.Candidates[0].Stamp.Ino == 0 {
		t.Fatal("check", code, checked)
	}
	if code := appInspectionHTTP(t, c, "POST", owner+"/check", "secret", api.ImageCatalogCheckRequest{Paths: []string{path, path}}, nil); code != 400 {
		t.Fatal("duplicate paths", code)
	}
	if err := os.WriteFile(path, []byte("changed"), 0600); err != nil {
		t.Fatal(err)
	}
	if code := appInspectionHTTP(t, c, "POST", owner+"/check", "secret", checkRequest, nil); code != 409 {
		t.Fatal("stale content", code)
	}
	select {
	case event := <-events:
		t.Fatal("private paths emitted shared event", event.name)
	default:
	}
	if code, _ := c.get("/api/v1/volume", nil); code != 409 {
		t.Fatal("catalog invented scan", code)
	}
	if code := appInspectionHTTP(t, c, "GET", "/api/v1/duplicates/folders/"+id, "secret", nil, nil); code != 410 {
		t.Fatal("catalog became exact-copy owner", code)
	}
	var retired api.ImageCatalogState
	if code := appInspectionHTTP(t, c, "DELETE", owner, "secret", nil, &retired); code != 200 || retired.State != "cancelled" || retired.Summary != nil {
		t.Fatal("retire", code, retired)
	}
	for _, route := range []struct{ method, path string }{{"GET", owner + "/entries"}, {"POST", owner + "/check"}, {"POST", base}} {
		var body any = checkRequest
		if route.path == base {
			body = req
		}
		if code := appInspectionHTTP(t, c, route.method, route.path, "secret", body, nil); code != 410 {
			t.Fatal("late retired access", code)
		}
	}
}
