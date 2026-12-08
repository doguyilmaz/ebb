package app

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestFolderRulesProjectAcrossBrowseWithoutRescanning(t *testing.T) {
	home, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	root := filepath.Join(home, "Work", "Projects")
	kept := filepath.Join(root, "Studio [A]")
	neighbor := filepath.Join(root, "Studio A")
	for _, path := range []string{kept, neighbor} {
		if err := os.MkdirAll(path, 0o700); err != nil {
			t.Fatal(err)
		}
		write(t, filepath.Join(path, "rough.bin"), 2<<20)
		if err := os.WriteFile(filepath.Join(path, "notes.txt"), []byte("Owned fixture"), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	env := &sys.Fake{HomeDir: home, GOOS: "darwin", Envs: map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"}}
	reader, err := New(env)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { <-reader.BeginShutdown() })
	ctx := context.Background()
	first, err := reader.Scan(ctx, ScanOptions{Root: root}, nil)
	if err != nil {
		t.Fatal(err)
	}
	writer, err := New(env)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { <-writer.BeginShutdown() })
	baseline := writer.Settings()
	changed := baseline
	changed.Protect = []string{`~/Work/Projects/Studio \[A\]/**`}
	if _, err := writer.SaveSettingsIfCurrent(baseline, changed); err != nil {
		t.Fatal(err)
	}

	chart, err := reader.Slice(root, 2, 0, 100)
	if err != nil || chart.Root.RuleProtection != "contains-rule" || len(chart.Root.Children) != 2 {
		t.Fatalf("chart: %+v, %v", chart, err)
	}
	for _, node := range chart.Root.Children {
		want := ""
		if node.Name == filepath.Base(kept) {
			want = "rule"
		}
		if node.RuleProtection != want || len(node.Children) == 0 {
			t.Fatalf("chart branch %s: %+v, want %q", node.Name, node, want)
		}
		for _, child := range node.Children {
			if child.Kind != tree.KindSmall && child.RuleProtection != want {
				t.Fatalf("chart child %s: %+v, want %q", child.Name, child, want)
			}
		}
	}
	opened, err := reader.Directory(ctx, kept, "", 10)
	if err != nil || len(opened.Items) != 2 {
		t.Fatalf("directory: %+v, %v", opened, err)
	}
	for _, item := range opened.Items {
		if item.CloudProtected || item.RuleProtection != "rule" {
			t.Fatalf("directory mislabeled %s: %+v", item.Path, item)
		}
		details, err := reader.Explain(item.Path)
		if err != nil || details.Item.RuleProtection != "rule" {
			t.Fatalf("details for %s: %+v, %v", item.Path, details, err)
		}
	}
	search, err := reader.Search(ctx, "rough.bin", 10)
	if err != nil || len(search.Items) != 2 || search.ScanID != first.Meta.ID {
		t.Fatalf("search: %+v, %v", search, err)
	}
	for _, item := range search.Items {
		if (item.RuleProtection == "rule") != (filepath.Dir(item.Path) == kept) {
			t.Fatalf("search mislabeled %s: %+v", item.Path, item)
		}
	}
	review, err := reader.Plan(clean.Request{Paths: []string{filepath.Join(kept, "rough.bin"), filepath.Join(neighbor, "rough.bin")}, Source: "ui"})
	if err != nil || len(review.Items) != 2 {
		t.Fatalf("review: %+v, %v", review, err)
	}
	for _, item := range review.Items {
		if (item.Blocked != "") != (filepath.Dir(item.Path) == kept) || (item.Blocked != "" && !strings.Contains(item.Blocked, `Studio \[A\]`)) {
			t.Fatalf("review diverged from Browse: %+v", item)
		}
	}
	if _, err := writer.SaveSettingsIfCurrent(changed, baseline); err != nil {
		t.Fatal(err)
	}
	details, err := reader.Explain(filepath.Join(kept, "notes.txt"))
	if err != nil || details.Item.RuleProtection != "" {
		t.Fatalf("removed rule stayed visible: %+v, %v", details, err)
	}
}
