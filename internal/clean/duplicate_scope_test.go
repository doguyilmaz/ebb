package clean

import (
	"crypto/sha256"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/dupes"
)

func TestDuplicatePlanRejectsPreviouslySavedAppOwnedCopies(t *testing.T) {
	for _, folder := range []string{"Library/Caches", "Tool.app/Contents", ".cache/data", "node_modules/pkg"} {
		t.Run(folder, func(t *testing.T) {
			env, home := sandboxEnv(t)
			paths := []string{filepath.Join(home, folder, "first.bin"), filepath.Join(home, folder, "second.bin")}
			group := dupes.Group{Size: 1 << 20, Hash: fmt.Sprintf("%x", sha256.Sum256(make([]byte, 1<<20)))}
			for _, path := range paths {
				mkfile(t, path, 1<<20)
				fi, err := os.Lstat(path)
				if err != nil {
					t.Fatal(err)
				}
				stamp, ok := dupes.StampOf(fi)
				if !ok {
					t.Fatal("fixture lacks a verifiable stamp")
				}
				group.Copies = append(group.Copies, dupes.Copy{Path: path, Bytes: 1 << 20, Stamp: &stamp})
			}
			pl := planner(env)
			pl.Tree = scanTree(t, home)
			// Model a prior engine's persisted result without asking the fixed
			// scanner to recreate the incorrect classification. Real stamps
			// remain current, so rejection must be due to location policy.
			pl.DuplicateResult = &dupes.Result{Root: filepath.Dir(paths[0]), Time: env.Now(), Groups: []dupes.Group{group}, Verification: dupes.StableFilesVerification}
			if _, err := pl.Plan(duplicateRequest(pl, paths[0])); !errors.Is(err, ErrDuplicateResultChanged) || !errors.Is(err, dupes.ErrExcludedScope) {
				t.Fatalf("old app-owned result entered review: %v", err)
			}
			for _, copy := range group.Copies {
				if err := copy.Stamp.Check(copy.Path); err != nil {
					t.Fatalf("review altered fixture: %v", err)
				}
			}
		})
	}
}
