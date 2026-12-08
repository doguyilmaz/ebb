package app

import (
	"context"
	"errors"
	"fmt"
	"testing"
	"testing/synctest"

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

func TestCanceledColdSearchDoesNotWaitForSharedRead(t *testing.T) {
	for _, role := range []string{"initiator", "waiter"} {
		t.Run(role, func(t *testing.T) {
			a := searchFixture(t, 3)
			if _, err := a.saveLast(a.cur); err != nil {
				t.Fatal(err)
			}
			fresh := &App{Env: a.Env}
			synctest.Test(t, func(t *testing.T) {
				loads, reading, release := holdReads(t)
				ctx, cancel := context.WithCancel(context.Background())
				defer cancel()
				active := make(chan error, 1)
				startActive := func() {
					go func() {
						got, err := fresh.Search(context.Background(), "cache", 1)
						if err == nil && (got.ScanID != "fixture-scan" || len(got.Items) != 1) {
							err = fmt.Errorf("active search returned %+v", got)
						}
						active <- err
					}()
				}
				if role == "waiter" {
					startActive()
					<-reading
				}
				abandoned := make(chan error, 1)
				go func() {
					got, err := fresh.Search(ctx, "cache", 1)
					if got.ScanID != "" || len(got.Items) != 0 {
						err = fmt.Errorf("abandoned search returned %+v", got)
					}
					abandoned <- err
				}()
				if role == "initiator" {
					<-reading
					startActive()
				}
				synctest.Wait()
				cancel()
				synctest.Wait()
				select {
				case err := <-abandoned:
					if !errors.Is(err, context.Canceled) {
						t.Errorf("abandoned query: %v", err)
					}
				default:
					t.Error("abandoned query remained blocked behind the saved scan read")
				}
				if role == "initiator" {
					drained := fresh.BeginShutdown()
					synctest.Wait()
					select {
					case <-drained:
						t.Error("shutdown did not wait for the shared load")
					default:
					}
				}
				close(release)
				if err := <-active; err != nil {
					t.Error(err)
				}
				<-fresh.BeginShutdown()
				if loads.Load() != 1 {
					t.Errorf("opened the same saved scan %d times", loads.Load())
				}
			})
		})
	}
}

func TestColdSearchReadPanicReleasesTheSharedLoad(t *testing.T) {
	a := searchFixture(t, 3)
	fresh := &App{Env: a.Env}
	read := readLast
	t.Cleanup(func() { readLast = read })
	readLast = func(*App) (*ScanResult, error) { panic("fixture reader failed") }
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	if got, err := fresh.Search(ctx, "cache", 1); !errors.Is(err, ErrNeverScanned) || len(got.Items) != 0 {
		t.Fatalf("failed cold read returned %+v, %v", got, err)
	}
	<-fresh.BeginShutdown()
	if fresh.loading != nil {
		t.Fatal("a failed reader left the shared load registered")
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

func BenchmarkColdSearchMillion(b *testing.B) {
	a := searchFixture(b, 1_000_000)
	if _, err := a.saveLast(a.cur); err != nil {
		b.Fatal(err)
	}
	a.cur = nil
	b.ReportAllocs()
	for b.Loop() {
		fresh := &App{Env: a.Env}
		ctx, cancel := context.WithCancel(context.Background())
		got, err := fresh.Search(ctx, "cache-0999999", 30)
		cancel()
		if err != nil || got.ScanID != "fixture-scan" || len(got.Items) != 1 {
			b.Fatalf("cold search returned %+v, %v", got, err)
		}
	}
}
