package clean

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/sys"
)

// Metadata-only review cost: the identical content proof is reused by both
// scopes. Neither mode executes a plan or includes the initial search cost.
func BenchmarkFolderDuplicateReviewScope(b *testing.B) {
	home := b.TempDir()
	root := filepath.Join(home, "Documents")
	if err := os.MkdirAll(root, 0700); err != nil {
		b.Fatal(err)
	}
	var paths []string
	for i := range 16 {
		path := filepath.Join(root, fmt.Sprintf("copy-%02d", i))
		if err := os.WriteFile(path, make([]byte, 1<<20), 0600); err != nil {
			b.Fatal(err)
		}
		paths = append(paths, path)
	}
	inventory, err := dupes.InspectFolder(context.Background(), root, nil)
	if err != nil {
		b.Fatal(err)
	}
	matches, err := inventory.Find(context.Background(), 1<<20, "", nil)
	if err != nil {
		b.Fatal(err)
	}
	proof, err := matches.Selection(context.Background(), matches.Snapshot().Time, paths[:1], nil)
	if err != nil {
		b.Fatal(err)
	}
	proof, err = proof.BindOwner(func() error { return nil })
	if err != nil {
		b.Fatal(err)
	}
	env := &sys.Fake{HomeDir: home, GOOS: "darwin", Time: time.Now()}
	for _, mode := range []struct {
		name  string
		roots []string
	}{{"each-target", paths[1:]}, {"verified-folder", []string{root}}} {
		b.Run(mode.name, func(b *testing.B) {
			planner := &Planner{Env: env, Roots: mode.roots, AutoExecute: "never"}
			b.ReportAllocs()
			for range b.N {
				plan, err := planner.PlanFolderDuplicates(context.Background(), proof, "benchmark")
				if err != nil || len(plan.Items) != 15 {
					b.Fatal("review", err)
				}
				for _, item := range plan.Items {
					if item.Blocked != "" || item.Path == paths[0] || item.Action.Kind != "trash" {
						b.Fatal("guard scope changed exact selection", item)
					}
				}
			}
		})
	}
}
