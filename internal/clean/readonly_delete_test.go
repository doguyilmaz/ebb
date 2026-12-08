package clean

import (
	"context"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
)

func lockedTree(t *testing.T, root string, sealed bool) {
	t.Helper()
	inner := filepath.Join(root, "10", "754dcd35")
	mkfile(t, filepath.Join(inner, "blob"), 1<<10)
	locked := map[string]os.FileMode{inner: 0o555, filepath.Join(root, "10"): 0o555}
	if sealed {
		mkfile(t, filepath.Join(root, "sealed", "blob"), 1<<10)
		locked[filepath.Join(root, "sealed")] = 0o000
	}
	for path, mode := range locked {
		if err := os.Chmod(path, mode); err != nil {
			t.Fatal(err)
		}
	}
	t.Cleanup(func() {
		filepath.WalkDir(root, func(path string, d os.DirEntry, err error) error {
			if d != nil && d.IsDir() {
				os.Chmod(path, 0o755)
			}
			return nil
		})
	})
}

func TestExecuteDeletesACacheWithReadOnlyFolders(t *testing.T) {
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "Library", "Caches", "dotslash")
	lockedTree(t, target, true)
	res, err := executor(env).Execute(context.Background(), planFor(t, env, target, finding.Regenerable), nil)
	leftovers, _ := filepath.Glob(filepath.Join(home, "Library", "Caches", ".ebb-delete-*"))
	if err != nil || res.Done != 1 || exists(target) || len(leftovers) != 0 {
		t.Fatalf("%+v leftovers=%v %v", res, leftovers, err)
	}
}

func TestEmptyTrashRemovesItemsWithReadOnlyFolders(t *testing.T) {
	env, home := sandboxEnv(t)
	trash := filepath.Join(home, ".Trash")
	lockedTree(t, filepath.Join(trash, "dotslash"), false)
	f := findingFor(trash, finding.Caution, finding.Action{Kind: "empty-trash"})
	p, err := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	if err != nil {
		t.Fatal(err)
	}
	p.Approved = true
	res, err := executor(env).Execute(context.Background(), p, nil)
	if err != nil || res.Done != 1 || exists(filepath.Join(trash, "dotslash")) {
		t.Fatalf("%+v %v", res, err)
	}
}

func TestALeftoverWithReadOnlyFoldersGoesToTheTrash(t *testing.T) {
	env, home := sandboxEnv(t)
	leftover := filepath.Join(home, "Library", "Caches", deleteStagePrefix+newID())
	lockedTree(t, leftover, false)
	plan := planFor(t, env, leftover, finding.Regenerable)
	if item := plan.Items[0]; item.Action.Kind != "trash" || item.Blocked != "" {
		t.Fatalf("the leftover was not planned for the Trash: %+v", item)
	}
	res, err := executor(env).Execute(context.Background(), plan, nil)
	if err != nil || res.Done != 1 || exists(leftover) {
		t.Fatalf("%+v %v", res, err)
	}
	t.Cleanup(func() {
		filepath.WalkDir(filepath.Join(home, ".Trash"), func(path string, d os.DirEntry, err error) error {
			if d != nil && d.IsDir() {
				os.Chmod(path, 0o755)
			}
			return nil
		})
	})
}
