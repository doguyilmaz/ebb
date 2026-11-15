package clean

import (
	"context"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestExplicitInspectionTreesCannotAuthorizeAnotherRecordedPath(t *testing.T) {
	env, home := sandboxEnv(t)
	chosen := filepath.Join(home, "Library/Preferences/chosen.plist")
	other := filepath.Join(home, "Library/Preferences/other.plist")
	mkfile(t, chosen, 512)
	mkfile(t, other, 512)
	res, err := walk.Inspect(context.Background(), walk.Options{Root: home}, []string{chosen, other}, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	pl := planner(env)
	pl.InspectionTrees = map[string]*tree.Tree{chosen: res.Tree}
	if pl.scanned(chosen) != "" {
		t.Fatal("explicit measured key refused")
	}
	if pl.scanned(other) == "" {
		t.Fatal("another recorded node bypassed exact inspection membership")
	}
	if pl.scanned(filepath.Dir(chosen)) == "" {
		t.Fatal("partial parent became an inspection grant")
	}
	if _, err := pl.Plan(Request{AppInspection: "unresolved", Paths: []string{chosen}}); err == nil {
		t.Fatal("unresolved client identity reached raw planner")
	}
}
