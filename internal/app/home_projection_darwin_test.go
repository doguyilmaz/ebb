package app

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/sources"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
)

func TestCanonicalHomeProjectionsKeepAppsPackagesAndPersonalAttribution(t *testing.T) {
	a, home, alias, _ := aliasHomeApp(t)
	appPath := filepath.Join(home, "Applications/Vendor/Fixture.app")
	write(t, filepath.Join(appPath, "Contents/MacOS/Fixture"), 1<<20)
	info := `<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.example.Fixture</string><key>CFBundleName</key><string>Fixture</string><key>CFBundleExecutable</key><string>Fixture</string><key>CFBundleShortVersionString</key><string>1.0.0</string></dict></plist>`
	if err := os.WriteFile(filepath.Join(appPath, "Contents/Info.plist"), []byte(info), 0600); err != nil {
		t.Fatal(err)
	}
	for _, relative := range []string{"Library/Caches/com.example.Fixture/data", "Library/Group Containers/group.com.example.Fixture/data", "Documents/keep.txt", "project/node_modules/owned-lib/index.js", ".bun/install/cache/owned-lib@1.0.0@@@1/data"} {
		write(t, filepath.Join(home, relative), 1<<20)
	}
	for _, relative := range []string{"project/package.json", "project/node_modules/owned-lib/package.json"} {
		if err := os.WriteFile(filepath.Join(home, relative), []byte(`{"name":"owned-lib","version":"1.0.0"}`), 0600); err != nil {
			t.Fatal(err)
		}
	}
	for _, root := range []string{alias, home} {
		if _, err := a.Scan(context.Background(), ScanOptions{Root: root, Full: true}, nil); err != nil {
			t.Fatal(err)
		}
		t.Run(filepath.Base(root), func(t *testing.T) {
			catalog, err := a.Apps(context.Background())
			if err != nil || len(catalog.Apps) != 1 {
				t.Errorf("scanned app disappeared: %+v %v", catalog, err)
			} else {
				value := catalog.Apps[0]
				cache := filepath.Join(root, "Library/Caches/com.example.Fixture")
				shared := filepath.Join(root, "Library/Group Containers/group.com.example.Fixture")
				if value.Path != filepath.Join(root, "Applications/Vendor/Fixture.app") || value.LeftoverBytes < 2<<20 || !slices.ContainsFunc(value.Leftovers, func(p finding.Target) bool { return p.Path == cache }) {
					t.Errorf("app lost its scanned path or related data: %+v", value)
				}
				if !slices.Contains(value.SharedPaths, shared) {
					t.Errorf("group-container shared status lost: %+v", value.SharedPaths)
				}
			}
			flows, err := a.Sources()
			if err != nil || !slices.ContainsFunc(flows.Nodes, func(n sources.Node) bool { return n.Column == 0 && n.Label == "~/Documents" }) || !slices.ContainsFunc(flows.Nodes, func(n sources.Node) bool { return n.ID == "k:yours" && n.Bytes >= 1<<20 }) {
				t.Errorf("personal files lost home attribution: %+v %v", flows.Nodes, err)
			}
			packages, err := a.Packages()
			if err != nil || packages.Projects != 1 || len(packages.Packages) != 1 || packages.Packages[0].Name != "owned-lib" || !slices.Contains(packages.Packages[0].Versions, "1.0.0") || len(packages.Cache) != 1 || packages.Cache[0].Name != "owned-lib" {
				t.Errorf("project or cache disappeared: %+v %v", packages, err)
			}
		})
	}
}

func TestPackagesRejectRetargetedHomeWithoutPoisoningCache(t *testing.T) {
	a, home, alias, _ := aliasHomeApp(t)
	write(t, filepath.Join(home, "project/package.json"), 10)
	write(t, filepath.Join(home, "project/node_modules/owned-lib/index.js"), 1<<20)
	if _, err := a.Scan(context.Background(), ScanOptions{Root: home, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	other := home + "-other"
	if err := os.Mkdir(other, 0700); err != nil {
		t.Fatal(err)
	}
	find := findPackages
	t.Cleanup(func() { findPackages = find })
	calls := 0
	findPackages = func(tr *tree.Tree, links volume.Firmlinks, home string, read func(string) ([]byte, error), limit int) sources.Packages {
		value := find(tr, links, home, read, limit)
		calls++
		if calls == 1 {
			if err := os.Remove(alias); err != nil {
				t.Fatal(err)
			}
			if err := os.Symlink(other, alias); err != nil {
				t.Fatal(err)
			}
		}
		return value
	}
	if value, err := a.Packages(); !errors.Is(err, errInspectionHomeChanged) || value.Projects != 0 {
		t.Fatalf("changed-home answer escaped: %+v %v", value, err)
	}
	if err := os.Remove(alias); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(home, alias); err != nil {
		t.Fatal(err)
	}
	for range 2 {
		value, err := a.Packages()
		if err != nil || value.Projects != 1 || len(value.Packages) != 1 {
			t.Fatalf("fresh retry lost packages: %+v %v", value, err)
		}
	}
	if calls != 2 {
		t.Fatalf("rejected answer was cached or unchanged retry was recomputed: %d reads", calls)
	}
}
