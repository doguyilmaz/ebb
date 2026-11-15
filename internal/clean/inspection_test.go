package clean

import (
	"context"
	"os"
	"path/filepath"
	"testing"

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
