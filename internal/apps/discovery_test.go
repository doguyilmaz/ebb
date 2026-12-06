package apps

import (
	"context"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestSelectedFolderDiscoversPortableAppsWithoutEmbeddedHelpers(t *testing.T) {
	s, home := fixture(t)
	downloads := filepath.Join(home, "Downloads")
	portable := filepath.Join(downloads, "Portable.APP")
	bundle(t, portable, "com.portable.App", "Portable", "Portable")
	bundle(t, filepath.Join(portable, "Contents", "Helpers", "Background.app"), "com.portable.Helper", "Background", "Background")
	bundle(t, filepath.Join(downloads, "Tools", "Editor.app"), "org.editor.App", "Editor", "Editor")
	res, err := walk.Scan(context.Background(), walk.Options{Root: downloads}, time.Hour, nil)
	if err != nil {
		t.Fatal(err)
	}
	s.Tree = res.Tree
	apps, complete := s.Installed(context.Background())
	var names []string
	for _, app := range apps {
		names = append(names, app.Name)
		if len(app.Leftovers) > 0 {
			t.Fatal("portable-only scan offered files outside Downloads")
		}
	}
	slices.Sort(names)
	if !complete || !slices.Equal(names, []string{"Editor", "Portable"}) {
		t.Fatalf("unexpected portable inventory: complete=%v names=%q", complete, names)
	}
}

func TestScanningAnApplicationBundleFindsThatApp(t *testing.T) {
	s, home := fixture(t)
	path := filepath.Join(home, "Applications", "Notely.app")
	res, err := walk.Scan(context.Background(), walk.Options{Root: path}, time.Hour, nil)
	if err != nil {
		t.Fatal(err)
	}
	s.Tree = res.Tree
	apps, complete := s.Installed(context.Background())
	if !complete || len(apps) != 1 || apps[0].Path != path || len(apps[0].Leftovers) != 0 {
		t.Fatalf("unexpected bundle-only inventory: complete=%v apps=%+v", complete, apps)
	}
}

func TestOverlappingDiscoveryRootsDoNotDuplicateApplications(t *testing.T) {
	s, _ := fixture(t)
	apps, complete := s.Installed(context.Background())
	if !complete || len(apps) != 2 {
		t.Fatalf("overlapping home and Applications roots: complete=%v count=%d", complete, len(apps))
	}
	if apps[0].Path == apps[1].Path {
		t.Fatal("same app returned twice")
	}
}
