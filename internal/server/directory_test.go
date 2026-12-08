package server

import (
	"context"
	"fmt"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
)

func TestDirectorySmallOnlyMixedSearchAndLimit(t *testing.T) {
	c, root := scanned(t)
	var got api.DirectoryResponse
	if status, body := c.get("/api/v1/directory?path="+url.QueryEscape(root+"/a"), &got); status != 200 || len(got.Items) != 2 || got.Items[1].Name != "note.txt" {
		t.Fatalf("%d %s", status, body)
	}
	fi, err := os.Lstat(root + "/a/note.txt")
	if err != nil {
		t.Fatal(err)
	}
	if got.Items[1].Alloc != uint64(fi.Sys().(*syscall.Stat_t).Blocks)*512 || got.Items[1].Alloc == 100 {
		t.Fatalf("allocated size replaced by logical bytes: %+v", got.Items[1])
	}
	var detail api.Explain
	if status, body := c.get("/api/v1/explain?path="+url.QueryEscape(root+"/a/note.txt"), &detail); status != 200 || detail.Item.Alloc != got.Items[1].Alloc || detail.Item.Path != root+"/a/note.txt" {
		t.Fatalf("small detail: %d %s", status, body)
	}
	if status, body := c.post("/api/v1/reveal", "", true, fmt.Sprintf(`{"path":%q}`, root+"/a/note.txt")); status != 204 {
		t.Fatalf("small reveal: %d %+v", status, body)
	}
	tiny := filepath.Join(root, "tiny")
	if err := os.Mkdir(tiny, 0700); err != nil {
		t.Fatal(err)
	}
	for i := range 2100 {
		if err := os.WriteFile(filepath.Join(tiny, fmt.Sprintf("item-%04d", i)), nil, 0600); err != nil {
			t.Fatal(err)
		}
	}
	name := "ZZ + café " + strings.Repeat("x", 180)
	if err := os.WriteFile(filepath.Join(tiny, name), []byte("small"), 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := c.app.Scan(context.Background(), app.ScanOptions{Root: root}, nil); err != nil {
		t.Fatal(err)
	}
	endpoint := "/api/v1/directory?path=" + url.QueryEscape(tiny)
	if status, body := c.get(endpoint+"&limit=25", &got); status != 200 || len(got.Items) != 25 || got.Matched != 2101 || got.Total != 2101 || !got.Truncated {
		t.Fatalf("%d %s", status, body)
	}
	if status, body := c.get(endpoint+"&limit=1&q="+url.QueryEscape("item-2099"), &got); status != 200 || len(got.Items) != 1 || got.Items[0].Name != "item-2099" || got.Truncated {
		t.Fatalf("search beyond cap: %d %s", status, body)
	}
	if status, body := c.get(endpoint+"&q="+url.QueryEscape("zz + CAFÉ"), &got); status != 200 || len(got.Items) != 1 || got.Items[0].Name != name {
		t.Fatalf("unicode search: %d %s", status, body)
	}
	if status, _ := c.get(endpoint+"&q=missing", &got); status != 200 || len(got.Items) != 0 || got.Matched != 0 || got.Total != 2101 {
		t.Fatalf("empty search: %+v", got)
	}
	if err := os.Mkdir(filepath.Join(tiny, "new folder"), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(tiny, "new large"), make([]byte, 2<<20), 0600); err != nil {
		t.Fatal(err)
	}
	if status, _ := c.get(endpoint, &got); status != 200 || got.Changed != 2 {
		t.Fatalf("changes not surfaced: %+v", got)
	}
}

func TestDirectoryReportsReadFailureAndRejectsEscapes(t *testing.T) {
	c, root := scanned(t)
	for _, path := range []string{"/etc", "relative", root + "/a\x00bad", root + "/../../etc"} {
		var problem api.Error
		if status, _ := c.get("/api/v1/directory?path="+url.QueryEscape(path), &problem); status != 400 || problem.Code != "outside-root" {
			t.Fatalf("%s: %d %+v", path, status, problem)
		}
	}
	if err := os.Rename(root+"/a", root+"/previous"); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(t.TempDir(), root+"/a"); err != nil {
		t.Fatal(err)
	}
	if status, _ := c.get("/api/v1/directory?path="+url.QueryEscape(root+"/a"), nil); status == 200 {
		t.Fatal("replaced directory returned success")
	}
	if err := os.Remove(root + "/a"); err != nil {
		t.Fatal(err)
	}
	if status, _ := c.get("/api/v1/directory?path="+url.QueryEscape(root+"/a"), nil); status == 200 {
		t.Fatal("missing directory returned empty success")
	}
	if err := os.Chmod(root+"/b", 0); err != nil {
		t.Fatal(err)
	}
	defer os.Chmod(root+"/b", 0700)
	if status, _ := c.get("/api/v1/directory?path="+url.QueryEscape(root+"/b"), nil); status == 200 {
		t.Fatal("unreadable directory returned empty success")
	}
}
