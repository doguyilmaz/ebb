package server

import (
	"context"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/dupes"
)

func TestFolderDuplicatesHTTPPrivateFreshSearchCancelAndNoGlobalScan(t *testing.T) {
	c := newClient(t)
	t.Cleanup(func() { <-c.app.BeginShutdown() })
	var health api.Health
	if code, _ := c.get("/api/v1/health", &health); code != 200 || !slices.Contains(health.Capabilities, "independent-folder-duplicates-v1") {
		t.Fatalf("folder search discovery: %d %+v", code, health)
	}
	root := filepath.Join(c.app.Env.Home(), "Documents")
	if err := os.MkdirAll(root, 0700); err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{"first.pdf", "copy.pdf"} {
		if err := os.WriteFile(filepath.Join(root, name), make([]byte, 2<<20), 0600); err != nil {
			t.Fatal(err)
		}
	}
	paired := pairedToken(t, c)
	id := strings.Repeat("e", 32)
	path := "/api/v1/duplicates/folders"
	req := api.FolderDuplicatesRequest{ID: id, Path: root, ReferencePath: filepath.Join(root, "first.pdf")}
	for _, token := range []string{"wrong", paired} {
		want := 403
		if token == "wrong" {
			want = 401
		}
		for _, route := range []struct{ method, suffix string }{{"POST", ""}, {"GET", "/" + id}, {"DELETE", "/" + id}} {
			if code := appInspectionHTTP(t, c, route.method, path+route.suffix, token, req, nil); code != want {
				t.Fatalf("private %s with %s: %d", route.method, token, code)
			}
		}
	}
	events := c.s.hub.subscribe()
	defer c.s.hub.unsubscribe(events)
	var initial api.FolderDuplicatesState
	if code := appInspectionHTTP(t, c, "POST", path, "secret", req, &initial); code != 202 || initial.ID != id {
		t.Fatalf("start: %d %+v", code, initial)
	}
	var ready api.FolderDuplicatesState
	if code := appInspectionHTTP(t, c, "GET", path+"/"+id+"?wait=1", "secret", nil, &ready); code != 200 || ready.State != "ready" || ready.Result == nil || len(ready.Result.Groups) != 1 {
		t.Fatalf("ready: %d %+v", code, ready)
	}
	if ready.Result.Verification != dupes.OwnedFolderVerification || ready.Result.ReferencePath != req.ReferencePath || ready.Result.Groups[0].Copies[0].Path != req.ReferencePath {
		t.Fatalf("reference identity: %+v", ready.Result)
	}
	select {
	case event := <-events:
		t.Fatalf("private search emitted shared event %s", event.name)
	default:
	}
	if code, _ := c.get("/api/v1/volume", nil); code != 409 {
		t.Fatalf("private search invented disk scan: %d", code)
	}
	if c.app.Duplicates().Result != nil {
		t.Fatal("private result entered global endpoint")
	}
	var cancelled api.FolderDuplicatesState
	if code := appInspectionHTTP(t, c, "DELETE", path+"/"+id, "secret", nil, &cancelled); code != 200 || cancelled.State != "cancelled" || cancelled.Result != nil {
		t.Fatalf("cancel: %d %+v", code, cancelled)
	}
	if code := appInspectionHTTP(t, c, "POST", path, "secret", req, nil); code != 410 {
		t.Fatalf("late reused id: %d", code)
	}
	for _, bad := range []api.FolderDuplicatesRequest{{ID: "bad", Path: root}, {ID: strings.Repeat("b", 32), Path: root + "/Library"}, {ID: strings.Repeat("c", 32), Path: root, ReferencePath: filepath.Dir(root)}} {
		if code := appInspectionHTTP(t, c, "POST", path, "secret", bad, nil); code != 400 {
			t.Fatalf("bad request status: %d", code)
		}
	}
	if _, err := c.app.FolderDuplicates(context.Background(), strings.Repeat("d", 32), false); err == nil {
		t.Fatal("unknown owner accepted")
	}
	for _, name := range []string{"first.pdf", "copy.pdf"} {
		if info, err := os.Stat(filepath.Join(root, name)); err != nil || info.Size() != 2<<20 {
			t.Fatalf("search changed fixture: %v", err)
		}
	}
}

func TestFolderDuplicatesChecksTheComparedFileBeforeAcceptingItAsReference(t *testing.T) {
	c := newClient(t)
	t.Cleanup(func() { <-c.app.BeginShutdown() })
	root := filepath.Join(c.app.Env.Home(), "Documents")
	if err := os.MkdirAll(root, 0700); err != nil {
		t.Fatal(err)
	}
	reference, copy := filepath.Join(root, "photo.png"), filepath.Join(root, "copy.png")
	for _, path := range []string{reference, copy} {
		if err := os.WriteFile(path, []byte("same original bytes"), 0600); err != nil {
			t.Fatal(err)
		}
	}
	info, err := os.Lstat(reference)
	if err != nil {
		t.Fatal(err)
	}
	stamp, ok := dupes.StampOf(info)
	if !ok {
		t.Fatal("missing file stamp")
	}
	path := "/api/v1/duplicates/folders"
	for index, equal := range []bool{true, false} {
		id := strings.Repeat([]string{"a", "b"}[index], 32)
		if !equal {
			if err := os.WriteFile(reference, []byte("same modified bytes"), 0600); err != nil {
				t.Fatal(err)
			}
		}
		req := api.FolderDuplicatesRequest{ID: id, Path: root, ReferencePath: reference, ReferenceStamp: &stamp}
		if code := appInspectionHTTP(t, c, "POST", path, "secret", req, nil); code != 202 {
			t.Fatalf("start: %d", code)
		}
		var terminal api.FolderDuplicatesState
		if code := appInspectionHTTP(t, c, "GET", path+"/"+id+"?wait=1", "secret", nil, &terminal); code != 200 {
			t.Fatalf("status: %d", code)
		}
		if equal {
			if terminal.State != "ready" || terminal.Result == nil || len(terminal.Result.Groups) != 1 || len(terminal.Result.Groups[0].Copies) != 2 {
				t.Fatalf("fresh reference: %+v", terminal)
			}
			keeper := terminal.Result.Groups[0].Copies[0]
			if keeper.Path != reference || keeper.Stamp == nil || *keeper.Stamp != stamp {
				t.Fatalf("keeper: %+v", keeper)
			}
		} else if terminal.State != "failed" || terminal.ErrorCode != "folder-reference-changed" || terminal.Result != nil || terminal.Inventory != nil {
			t.Fatalf("stale comparison supplied search evidence: %+v", terminal)
		}
	}
}
