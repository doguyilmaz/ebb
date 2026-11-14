package app

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/clean"
)

func TestImmediateIncrementalScanFindsANewFolder(t *testing.T) {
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
			updated, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil)
			if err != nil {
				t.Fatal(err)
			}
			if _, exists := updated.Tree.Lookup(folder); !exists {
				t.Fatalf("new folder missing: before=%+v after=%+v", baseline.Meta, updated.Meta)
			}
			if !updated.Meta.Incremental {
				t.Fatal("freshness must not be achieved by always replacing the incremental scan with a full scan")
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
}

func TestLiveImmediateIncrementalScanFindsANewFolder(t *testing.T) {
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
			updated, err := a.Scan(ctx, ScanOptions{Root: root}, nil)
			if err != nil {
				t.Fatal(err)
			}
			if _, exists := updated.Tree.Lookup(folder); !exists {
				t.Fatalf("live new folder missing: before=%+v after=%+v", baseline.Meta, updated.Meta)
			}
			if !updated.Meta.Incremental {
				t.Fatal("live scan unexpectedly fell back to a full scan")
			}
		})
	}
}
