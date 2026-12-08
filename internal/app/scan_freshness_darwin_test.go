package app

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestImmediateIncrementalScanFindsANewFolder(t *testing.T) {
	incremental := 0
	for iteration := range 30 {
		t.Run(fmt.Sprintf("creation-%02d", iteration), func(t *testing.T) {
			a, root := testApp(t)
			baseline, err := a.Scan(context.Background(), ScanOptions{Root: root, Full: true}, nil)
			if err != nil {
				t.Fatal(err)
			}
			folder := filepath.Join(root, "just-created")
			if err := os.Mkdir(folder, 0700); err != nil {
				t.Fatal(err)
			}
			if err := os.WriteFile(filepath.Join(folder, "tiny.txt"), []byte("fresh data"), 0600); err != nil {
				t.Fatal(err)
			}
			started, checked := time.Now(), false
			updated, err := a.Scan(context.Background(), ScanOptions{Root: root}, func(p walk.Progress) {
				checked = checked || p.Phase == "checking-changes"
			})
			if err != nil {
				t.Fatal(err)
			}
			if _, exists := lookupScannedFixture(t, a, updated, folder); !exists {
				t.Fatalf("new folder missing: before=%+v after=%+v", baseline.Meta, updated.Meta)
			}
			if !checked {
				t.Fatal("scan skipped the incremental change check")
			}
			if updated.Meta.Incremental {
				incremental++
			} else {
				t.Logf("safe full-scan fallback after %s", time.Since(started))
			}
			plan, err := a.Plan(clean.Request{Paths: []string{filepath.Join(folder, "tiny.txt")}})
			if err != nil || len(plan.Items) != 1 || plan.Items[0].Blocked != "" || plan.Bytes == 0 {
				t.Fatalf("new small-file review: %+v %v", plan, err)
			}
			if got, want := updated.Tree.Node(updated.Tree.Root()).Files, baseline.Tree.Node(baseline.Tree.Root()).Files+1; got != want {
				t.Fatalf("files=%d want=%d", got, want)
			}
		})
	}
	// Native delivery can miss the interactive deadline, which deliberately
	// falls back to a full scan. Every trial must find/review the new file;
	// the series must also exercise the real incremental path, not force full.
	t.Logf("immediate scans: incremental=%d full=%d", incremental, 30-incremental)
	if incremental == 0 {
		t.Fatal("all scans fell back; the incremental path was never exercised")
	}
}

func TestLiveImmediateIncrementalScanFindsANewFolder(t *testing.T) {
	incremental := 0
	for iteration := range 30 {
		t.Run(fmt.Sprintf("creation-%02d", iteration), func(t *testing.T) {
			a, root := testApp(t)
			ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
			a.watchCtx = ctx
			defer func() {
				cancel()
				if a.watch != nil {
					a.watch.stop()
					<-a.watch.ended
				}
			}()
			baseline, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
			if err != nil {
				t.Fatal(err)
			}
			if !a.watch.set.waitReady(ctx) {
				t.Fatal("watcher did not become ready")
			}
			folder := filepath.Join(root, "just-created")
			if err := os.Mkdir(folder, 0700); err != nil {
				t.Fatal(err)
			}
			if err := os.WriteFile(filepath.Join(folder, "tiny.txt"), []byte("fresh data"), 0600); err != nil {
				t.Fatal(err)
			}
			started, checked := time.Now(), false
			updated, err := a.Scan(ctx, ScanOptions{Root: root}, func(p walk.Progress) {
				checked = checked || p.Phase == "checking-changes"
			})
			if err != nil {
				t.Fatal(err)
			}
			if _, exists := lookupScannedFixture(t, a, updated, folder); !exists {
				t.Fatalf("live new folder missing: before=%+v after=%+v", baseline.Meta, updated.Meta)
			}
			if !checked {
				t.Fatal("live scan skipped the incremental change check")
			}
			if updated.Meta.Incremental {
				incremental++
			} else {
				t.Logf("safe live full-scan fallback after %s", time.Since(started))
			}
		})
	}
	t.Logf("live immediate scans: incremental=%d full=%d", incremental, 30-incremental)
	if incremental == 0 {
		t.Fatal("all live scans fell back; the incremental path was never exercised")
	}
}
