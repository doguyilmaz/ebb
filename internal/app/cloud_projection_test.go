package app

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestCloudProtectionProjectsFromAnExistingSnapshot(t *testing.T) {
	home, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	protected := map[string]bool{"MEGA": true, "MEGA archive": false, "Native provider": true}
	tr := tree.New(home)
	tr.Write(func(w *tree.Writer) {
		for name := range protected {
			var flags tree.Flag
			if name == "Native provider" {
				flags = tree.FlagSyncRoot
			}
			folder := w.AddDir(tr.Root(), []byte(name), 0, flags)
			child := w.AddDir(folder, []byte("Projects"), 0, 0)
			w.AddFile(child, []byte("delivery.bin"), tree.KindFile, 2<<20, 2<<20, 2<<20, 1, 0)
		}
	})
	for name := range protected {
		path := filepath.Join(home, name, "Projects")
		if err := os.MkdirAll(path, 0o700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(path, "Read me.txt"), []byte("owned note"), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	tr.Finish()
	env := &sys.Fake{HomeDir: home, GOOS: "darwin", Envs: map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"}}
	result := &ScanResult{Tree: tr}
	result.Meta.ID = "existing-snapshot"
	if _, err := (&App{Env: env}).saveLast(result); err != nil {
		t.Fatal(err)
	}
	a := &App{Env: env}
	assertProtection := func(items []api.Item, count int) {
		t.Helper()
		if len(items) != count {
			t.Fatalf("result count %d, want %d", len(items), count)
		}
		for _, item := range items {
			bucket := filepath.Base(filepath.Dir(filepath.Dir(item.Path)))
			if want, ok := protected[bucket]; !ok || item.CloudProtected != want {
				t.Errorf("%s: cloud protection %v, want %v", item.Path, item.CloudProtected, want)
			}
		}
	}

	ctx := context.Background()
	matches, err := a.Search(ctx, "delivery", 10)
	if err != nil || matches.ScanID != result.Meta.ID {
		t.Fatalf("search: %+v %v", matches, err)
	}
	assertProtection(matches.Items, 3)
	files, err := a.Files(home, 0, 0, 10)
	if err != nil {
		t.Fatal(err)
	}
	assertProtection(files.Items, 3)
	slice, err := a.Slice(home, 3, 0, 100)
	if err != nil || slice.Root.CloudProtected || len(slice.Root.Children) != 3 {
		t.Fatalf("root slice: %+v %v", slice, err)
	}
	for _, node := range slice.Root.Children {
		want := protected[node.Name]
		if node.CloudProtected != want || node.Children[0].Children[0].CloudProtected != want {
			t.Errorf("slice %s: protection did not stay in its own subtree", node.Name)
		}
		path := filepath.Join(home, node.Name, "Projects")
		subslice, err := a.Slice(path, 1, 0, 100)
		if err != nil || subslice.Root.CloudProtected != want || subslice.Root.Children[0].CloudProtected != want {
			t.Errorf("nested slice %s did not retain its ancestry: %+v %v", path, subslice, err)
		}
		children, err := a.Children(path, 10, false)
		if err != nil {
			t.Fatal(err)
		}
		assertProtection(children.Items, 1)
		list, err := a.Directory(ctx, path, "", 10)
		if err != nil {
			t.Fatal(err)
		}
		assertProtection(list.Items, 2)
		for _, name := range []string{"delivery.bin", "Read me.txt"} {
			details, err := a.ExplainContext(ctx, filepath.Join(path, name))
			if err != nil {
				t.Fatal(err)
			}
			assertProtection([]api.Item{details.Item}, 1)
		}
	}
}

func TestSelectedSyncRootProtectsBrowseAndReviewAfterReload(t *testing.T) {
	for _, synced := range []bool{true, false} {
		home, err := filepath.EvalSymlinks(t.TempDir())
		if err != nil {
			t.Fatal(err)
		}
		root := filepath.Join(home, "Custom workspace", "Selected")
		folder := filepath.Join(root, "Delivered")
		path := filepath.Join(folder, "Master.bin")
		if err := os.MkdirAll(folder, 0o700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, []byte("owned fixture"), 0o600); err != nil {
			t.Fatal(err)
		}
		info, err := os.Stat(path)
		if err != nil {
			t.Fatal(err)
		}
		tr := tree.New(root)
		tr.Write(func(w *tree.Writer) {
			if synced {
				w.SetFlags(tr.Root(), tree.FlagSyncRoot)
			}
			dir := w.AddDir(tr.Root(), []byte("Delivered"), 0, 0)
			w.AddFile(dir, []byte("Master.bin"), tree.KindFile, 4096, 4096, 13, info.ModTime().Unix(), 0)
		})
		tr.Finish()
		env := &sys.Fake{HomeDir: home, GOOS: "darwin", Envs: map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"}}
		result := &ScanResult{Tree: tr}
		result.Meta.ID = "selected-root"
		if _, err := (&App{Env: env}).saveLast(result); err != nil {
			t.Fatal(err)
		}
		a := &App{Env: env}
		chart, err := a.Slice(root, 3, 0, 100)
		if err != nil || chart.Root.CloudProtected != synced || chart.Root.Children[0].Children[0].CloudProtected != synced {
			t.Fatalf("chart did not project the selected scope (synced=%v): %+v, %v", synced, chart, err)
		}
		matches, err := a.Search(context.Background(), "Master.bin", 10)
		if err != nil || len(matches.Items) != 1 || matches.Items[0].CloudProtected != synced {
			t.Fatalf("search did not project the selected scope (synced=%v): %+v, %v", synced, matches, err)
		}
		plan, err := a.Plan(clean.Request{Paths: []string{path}, Source: "ui"})
		if err != nil || len(plan.Items) != 1 {
			t.Fatalf("review: %+v, %v", plan, err)
		}
		why := plan.Items[0].Blocked
		if synced && !strings.Contains(why, "cloud-synced") || !synced && why != "" {
			t.Fatalf("review protection for synced=%v: %q", synced, why)
		}
	}
}
