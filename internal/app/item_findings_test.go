package app

import (
	"context"
	"errors"
	"fmt"
	"path/filepath"
	"reflect"
	"slices"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/finding"
)

func TestItemFindingsMatchRecordedPathBoundariesAndOrder(t *testing.T) {
	paths := []string{"/", "/A", "/A", "/A/", "/A/cache", "/A/cache/one", "/A/child", "/AB", "/A-extra", "/a", "/É", "/E\u0301", "/🗂", "/other"}
	findings := []finding.Finding{
		{ID: "second", Targets: []finding.Target{{Path: "/A/cache"}, {Path: "/A/cache/one"}, {Path: "/A/cache"}, {Path: "/A-extra"}}},
		{ID: "first", Targets: []finding.Target{{Path: "/AB/inside"}, {Path: "/E\u0301"}, {Path: "/🗂/folder/file"}}},
		{ID: "second", Targets: []finding.Target{{Path: "/A"}, {Path: "/A"}}},
	}
	for _, count := range []int{1, 8, len(paths)} {
		for _, groups := range [][]finding.Finding{nil, findings[:1], findings} {
			items := make([]api.Item, count)
			for i := range items {
				items[i].Path = paths[i]
			}
			if err := attachItemFindings(t.Context(), items, groups); err != nil {
				t.Fatal(err)
			}
			for _, item := range items {
				var want []string
				for _, f := range groups {
					if slices.ContainsFunc(f.Targets, func(target finding.Target) bool { return within(target.Path, item.Path) }) {
						want = append(want, f.ID)
					}
				}
				if !reflect.DeepEqual(item.Findings, want) {
					t.Errorf("%d rows, %q: got %v, want %v", count, item.Path, item.Findings, want)
				}
			}
			ctx, cancel := context.WithCancel(t.Context())
			cancel()
			if err := attachItemFindings(ctx, items, groups); !errors.Is(err, context.Canceled) {
				t.Fatal("abandoned listing returned", err)
			}
		}
	}
}

func TestBrowseUsesCurrentFindingsOnlyForRecordedRows(t *testing.T) {
	a, root := testApp(t)
	t.Cleanup(func() { <-a.BeginShutdown() })
	root = filepath.Join(root, "Mixed")
	recorded := filepath.Join(root, "Recorded")
	folded := filepath.Join(root, "small.txt")
	write(t, filepath.Join(recorded, "photo.raw"), 2<<20)
	write(t, folded, 12)
	r, err := a.Scan(t.Context(), ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	for _, id := range []string{"old", "replacement"} {
		a.mu.Lock()
		r.Findings = []finding.Finding{{ID: id, Targets: []finding.Target{{Path: recorded}, {Path: folded}}}}
		a.mu.Unlock()
		got, err := a.Directory(t.Context(), root, "", 20)
		if err != nil || len(got.Items) != 2 {
			t.Fatalf("mixed listing: %+v, %v", got, err)
		}
		for _, item := range got.Items {
			var want []string
			if item.Path == recorded {
				want = []string{id}
			}
			if !reflect.DeepEqual(item.Findings, want) {
				t.Errorf("%s: got %v, want %v", item.Path, item.Findings, want)
			}
		}
		child, err := a.Explain(filepath.Join(recorded, "photo.raw"))
		if err != nil || len(child.Item.Findings) != 0 || len(child.Findings) != 1 || child.Findings[0].ID != id {
			t.Fatalf("child of a target: %+v, %v", child, err)
		}
	}
}

func TestChildrenCancellationPrecedesSavedScanIO(t *testing.T) {
	ctx, cancel := context.WithCancel(t.Context())
	cancel()
	if _, err := (&App{}).ChildrenContext(ctx, "", 10, false); !errors.Is(err, context.Canceled) {
		t.Fatalf("abandoned saved listing: %v", err)
	}
}

func BenchmarkListingWithFindings(b *testing.B) {
	const count = 1750
	a := searchFixture(b, count)
	targets := make([]finding.Target, count)
	for i := range targets {
		targets[i].Path = fmt.Sprintf("/scan/cache-%07d.bin", i)
	}
	a.cur.Findings = []finding.Finding{{ID: "fixture", Targets: targets}}
	for _, limit := range []int{1, 120, count} {
		b.Run(fmt.Sprint(limit), func(b *testing.B) {
			b.ReportAllocs()
			for b.Loop() {
				got, err := a.ChildrenContext(b.Context(), "/scan", limit, false)
				if err != nil || len(got.Items) != limit || !slices.Equal(got.Items[0].Findings, []string{"fixture"}) {
					b.Fatalf("missing row finding: %v", err)
				}
			}
		})
	}
}
