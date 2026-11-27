package clean

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestInspectionCannotAuthorizePartialFoldersOrUnseenSmallSiblings(t *testing.T) {
	env, home := sandboxEnv(t)
	dir := filepath.Join(home, "Library", "Preferences")
	chosen, kept := filepath.Join(dir, "chosen.plist"), filepath.Join(dir, "kept.plist")
	mkfile(t, chosen, 512)
	mkfile(t, kept, 512)
	res, err := walk.Inspect(context.Background(), walk.Options{Root: home}, []string{chosen}, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	p := planner(env)
	p.Tree = res.Tree
	if reason := p.scanned(chosen); reason != "" {
		t.Fatalf("selected file refused: %s", reason)
	}
	for _, path := range []string{dir, kept} {
		if p.scanned(path) == "" {
			t.Fatalf("uninspected path authorized: %s", path)
		}
	}
}

func TestASymlinkNodeCannotVouchForAnUnscannedSmallDescendant(t *testing.T) {
	env, home := sandboxEnv(t)
	actual := filepath.Join(home, "kept", "secret")
	mkfile(t, actual, 512)
	alias := filepath.Join(home, "alias")
	if err := os.Symlink(filepath.Dir(actual), alias); err != nil {
		t.Fatal(err)
	}
	res, err := walk.Inspect(context.Background(), walk.Options{Root: home}, []string{filepath.Join(alias, "secret")}, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	p := planner(env)
	p.Tree = res.Tree
	if p.scanned(filepath.Join(alias, "secret")) == "" {
		t.Fatal("a symlink was accepted as a scanned parent directory")
	}
}

func TestSelectedFolderCannotAuthorizeUninspectedDescendants(t *testing.T) {
	for _, flag := range []tree.Flag{tree.FlagPartial, tree.FlagSyncRoot, tree.FlagDenied} {
		t.Run(fmt.Sprintf("flag=%d", flag), func(t *testing.T) {
			env, home := sandboxEnv(t)
			parent := filepath.Join(home, "work", "selected")
			child := filepath.Join(parent, "nested")
			sibling := filepath.Join(parent, "known-file")
			mkfile(t, filepath.Join(child, "data"), 512)
			mkfile(t, sibling, 512)
			res, err := walk.Scan(context.Background(), walk.Options{Root: home}, 0, nil)
			if err != nil {
				t.Fatal(err)
			}
			id, ok := res.Tree.Lookup(child)
			if !ok {
				t.Fatal("fixture child missing")
			}
			res.Tree.Write(func(w *tree.Writer) { w.SetFlags(id, flag) })
			p := planner(env)
			p.Tree = res.Tree
			plan, err := p.Plan(Request{Paths: []string{parent}})
			if err != nil || len(plan.Items) != 1 {
				t.Fatalf("plan: %+v %v", plan, err)
			}
			if plan.Items[0].Blocked == "" {
				t.Fatal("parent removal bypassed an uninspected descendant")
			}
			if flag == tree.FlagDenied && p.scanned(child) == "" {
				t.Fatal("the unreadable folder itself was authorized")
			}
			if p.scanned(sibling) != "" {
				t.Fatal("unrelated measured file was refused")
			}
		})
	}
}
