package server

import (
	"context"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestBrowseUsesSavedPathsAcrossMacOSAliases(t *testing.T) {
	base, err := os.MkdirTemp("/tmp", "ebb-browse-alias-")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(base) })
	root := filepath.Join(base, "Disk")
	folder := "A+B & notes"
	if err := os.MkdirAll(filepath.Join(root, folder), 0700); err != nil {
		t.Fatal(err)
	}
	for _, file := range []struct {
		name string
		size int
	}{{"small #1.txt", 17}, {"large.bin", 2 << 20}} {
		if err := os.WriteFile(filepath.Join(root, folder, file.name), make([]byte, file.size), 0600); err != nil {
			t.Fatal(err)
		}
	}
	customAlias := filepath.Join(base, "CustomAlias")
	if err := os.Symlink(root, customAlias); err != nil {
		t.Fatal(err)
	}

	for _, mode := range []struct {
		name  string
		root  string
		bound bool
	}{{"private root", "/private" + root, false}, {"short root", root, false}, {"bound root", "/private" + root, true}} {
		t.Run(mode.name, func(t *testing.T) {
			c := newClient(t)
			ctx := context.Background()
			options := app.ScanOptions{Root: mode.root, Full: true}
			if mode.bound {
				identity, err := walk.CaptureScanRootIdentity(ctx, mode.root)
				if err != nil {
					t.Fatal(err)
				}
				options.ExpectedRootIdentity = identity
			}
			scan, err := c.app.Scan(ctx, options, nil)
			if err != nil {
				t.Fatal(err)
			}
			if scan.Meta.Root != mode.root || scan.Meta.RootIdentity != options.ExpectedRootIdentity {
				t.Fatalf("saved scan changed root or identity: %+v", scan.Meta)
			}
			wantFolder := filepath.Join(mode.root, folder)
			for _, requestRoot := range []string{"/private" + root, root} {
				path := filepath.Join(requestRoot, folder)
				var chart api.SliceResponse
				if status, body := c.get("/api/v1/tree?path="+url.QueryEscape(path), &chart); status != http.StatusOK || chart.Path != wantFolder {
					t.Fatalf("tree for %q: %d %s", path, status, body)
				}
				var dir api.DirectoryResponse
				if status, body := c.get("/api/v1/directory?path="+url.QueryEscape(path), &dir); status != http.StatusOK || dir.Path != wantFolder || len(dir.Items) != 2 {
					t.Fatalf("directory for %q: %d %s", path, status, body)
				}
				var children api.ChildrenResponse
				if status, body := c.get("/api/v1/children?small=1&path="+url.QueryEscape(path), &children); status != http.StatusOK || children.Path != wantFolder || len(children.Items) != 1 || len(children.Small) != 1 {
					t.Fatalf("children for %q: %d %s", path, status, body)
				}
				for _, name := range []string{"small #1.txt", "large.bin"} {
					var detail api.Explain
					if status, body := c.get("/api/v1/explain?path="+url.QueryEscape(filepath.Join(path, name)), &detail); status != http.StatusOK || detail.Item.Path != filepath.Join(wantFolder, name) {
						t.Fatalf("detail for %q: %d %s", filepath.Join(path, name), status, body)
					}
				}
			}
			for _, path := range []string{filepath.Join(customAlias, folder), root + "-elsewhere/" + folder, root + "/../elsewhere", root + "/bad\x00path"} {
				var response api.Error
				if status, body := c.get("/api/v1/directory?path="+url.QueryEscape(path), &response); status != http.StatusBadRequest || response.Code != "outside-root" {
					t.Fatalf("unexpected directory response for %q: %d %s", path, status, body)
				}
			}
			if mode.bound {
				if err := os.Rename(root, root+".previous"); err != nil {
					t.Fatal(err)
				}
				if err := os.MkdirAll(filepath.Join(root, folder), 0700); err != nil {
					t.Fatal(err)
				}
				query := "?path=" + url.QueryEscape(filepath.Join(root, folder))
				var response api.Error
				if status, body := c.get("/api/v1/directory"+query, &response); status != http.StatusConflict || response.Code != "scan-location-changed" {
					t.Fatalf("read from replaced root: %d %s", status, body)
				}
				var saved api.SliceResponse
				if status, body := c.get("/api/v1/tree"+query, &saved); status != http.StatusOK || saved.Path != wantFolder || saved.Root == nil || saved.Root.Files != 2 {
					t.Fatalf("lost the saved map after replacement: %d %s", status, body)
				}
			}
		})
	}
}
