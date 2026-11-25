package app

import (
	"context"
	"errors"
	"fmt"
	"testing"

	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
)

func searchFixture(t testing.TB, count int) *App {
	t.Helper()
	home := t.TempDir()
	a, err := New(&sys.Fake{HomeDir: home, GOOS: "darwin", Envs: map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"}})
	if err != nil {
		t.Fatal(err)
	}
	tr := tree.New("/scan")
	tr.Write(func(w *tree.Writer) {
		for i := range count {
			size := uint64((i*7919)%count+1) * 4096
			w.AddFile(tr.Root(), fmt.Appendf(nil, "cache-%07d.bin", i), tree.KindFile, size, size, size, 1, 0)
		}
	})
	a.cur = &ScanResult{Tree: tr}
	a.cur.Meta.ID = "fixture-scan"
	if err := state.SaveJSON(a.statePath("last.json"), a.cur); err != nil {
		t.Fatal(err)
	}
	a.curFile = fileNow(a.statePath("last.json"))
	return a
}

func TestSearchIncludesLargestMatchBeyondOldCandidateCutoff(t *testing.T) {
	a := searchFixture(t, 100_001)
	a.cur.Tree.Write(func(w *tree.Writer) {
		w.AddFile(a.cur.Tree.Root(), []byte("cache-largest.bin"), tree.KindFile, 1<<40, 1<<40, 1<<40, 1, 0)
	})
	got, err := a.Search(context.Background(), "cache", 1)
	if err != nil {
		t.Fatal(err)
	}
	if len(got.Items) != 1 || got.Items[0].Name != "cache-largest.bin" {
		t.Fatalf("largest match omitted after the first 100,000 candidates: %+v", got.Items)
	}
}

func TestSearchCancellationPrecedesSavedScanIO(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	// An already-abandoned query does not even need an initialized environment.
	_, err := (&App{}).Search(ctx, "cache", 30)
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("canceled query: %v", err)
	}
}

func TestSearchReturnsNonNullEmptyItemsAndPreservesNotes(t *testing.T) {
	a := searchFixture(t, 3)
	if err := a.SetNote("path:/scan/cache-0000000.bin", "Keep this export"); err != nil {
		t.Fatal(err)
	}
	got, err := a.Search(context.Background(), "cache-0000000", 30)
	if err != nil || got.ScanID != "fixture-scan" || len(got.Items) != 1 || got.Items[0].Note != "Keep this export" {
		t.Fatalf("file metadata lost: %+v, %v", got, err)
	}
	for _, query := range []struct {
		pattern string
		limit   int
	}{{"missing", 30}, {"cache", 0}} {
		got, err := a.Search(context.Background(), query.pattern, query.limit)
		if err != nil || got.ScanID != "fixture-scan" || got.Items == nil || len(got.Items) != 0 {
			t.Fatalf("empty result changed: %+v, %v", got, err)
		}
	}
}

func BenchmarkSearchMillion(b *testing.B) {
	a := searchFixture(b, 1_000_000)
	// Measure a warm published scan; first-use sharing accounting is separate.
	a.cur.Tree.Reclaimable(a.cur.Tree.Root())
	for _, query := range []struct{ name, value string }{
		{"common", "cache"}, {"rare", "cache-0999999"}, {"missing", "not-present"}, {"glob", "*.bin"},
		{"glob-prefix", "cache-07[0-9]*.bin"},
		{"glob-suffix-miss", "cache-[0-9]*.heic"},
		{"glob-broad", "*[1-3]??.bin"},
	} {
		b.Run(query.name, func(b *testing.B) {
			b.ReportAllocs()
			for b.Loop() {
				if _, err := a.Search(context.Background(), query.value, 30); err != nil {
					b.Fatal(err)
				}
			}
		})
	}
}
