package apps

import (
	"context"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestInspectionListsOnlyRecordedAppDataAndCannotProveAnOrphanInventory(t *testing.T) {
	s, home := fixture(t)
	app := filepath.Join(home, "Applications", "Notely.app")
	pref := filepath.Join(home, "Library", "Preferences", "com.example.Notely.plist")
	put(t, pref, 512)
	unselected := pref[:len(pref)-len(".plist")] + ".helper.plist"
	put(t, unselected, 512)
	res, err := walk.Inspect(context.Background(), walk.Options{Root: home}, []string{app, pref}, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	s.Tree = res.Tree
	list, complete := s.Installed(context.Background())
	if complete || len(list) != 1 {
		t.Fatalf("private inspection became a complete inventory: %v %+v", complete, list)
	}
	if len(list[0].Leftovers) != 1 || list[0].Leftovers[0].Path != pref {
		t.Fatalf("unrecorded app data offered: %+v", list[0].Leftovers)
	}
	for _, path := range []string{unselected, filepath.Dir(pref)} {
		if _, ok := s.target(path); ok {
			t.Fatalf("uninspected target offered: %s", path)
		}
	}
}
