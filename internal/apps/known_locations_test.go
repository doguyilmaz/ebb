package apps

import (
	"context"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestKnownAppDataUsesExactDefaultsAndKeepsSharedLocations(t *testing.T) {
	s, home := fixture(t)
	bundle(t, filepath.Join(home, "Applications", "Renamed Browser.app"), "com.google.Chrome", "Renamed Browser", "Chrome")
	bundle(t, filepath.Join(home, "Applications", "Renamed Editor.app"), "com.microsoft.VSCode", "Renamed Editor", "Electron")
	bundle(t, filepath.Join(home, "Applications", "Lookalike.app"), "com.microsoft.VSCode.Other", "Lookalike", "Other")
	for _, path := range []string{
		"Library/Application Support/Google/Chrome/Default/History",
		"Library/Caches/Google/Chrome/Default/data",
		"Library/Application Support/Google/Chrome Beta/Default/History",
		"Library/Application Support/Google/OtherProduct/data",
		"Library/Caches/Google/OtherProduct/data",
		"Library/Application Support/Code/User/settings.json",
		".vscode/extensions/data", ".vscode/argv.json", ".vscode-shared/data",
		".vscode-insiders/data", ".vscode-project/data",
	} {
		put(t, filepath.Join(home, path), 1024)
	}
	res, err := walk.Scan(context.Background(), walk.Options{Root: home}, time.Minute, nil)
	if err != nil {
		t.Fatal(err)
	}
	s.Tree = res.Tree
	installed, complete := s.Installed(context.Background())
	if !complete || len(installed) != 5 {
		t.Fatal("incomplete fixture inventory")
	}
	for _, app := range installed {
		var want []string
		switch app.BundleID {
		case "com.google.Chrome":
			want = []string{"Library/Application Support/Google/Chrome", "Library/Caches/Google/Chrome"}
		case "com.microsoft.VSCode":
			want = []string{".vscode/argv.json", ".vscode/extensions", ".vscode-shared", "Library/Application Support/Code"}
			if !slices.Contains(app.SharedPaths, filepath.Join(home, ".vscode-shared")) {
				t.Error("shared editor data must be kept")
			}
		case "com.microsoft.VSCode.Other":
			if len(app.Leftovers) != 0 {
				t.Errorf("lookalike ID gained known defaults: %+v", app.Leftovers)
			}
			continue
		default:
			continue
		}
		var got []string
		for _, target := range app.Leftovers {
			rel, _ := filepath.Rel(home, target.Path)
			got = append(got, rel)
		}
		slices.Sort(got)
		slices.Sort(want)
		if !slices.Equal(got, want) {
			t.Errorf("%s data: got %q, want %q", app.BundleID, got, want)
		}
	}
	res, err = walk.Scan(context.Background(), walk.Options{Root: filepath.Join(home, "Applications")}, time.Minute, nil)
	if err != nil {
		t.Fatal(err)
	}
	s.Tree = res.Tree
	installed, _ = s.Installed(context.Background())
	for _, app := range installed {
		if len(app.Leftovers) != 0 {
			t.Errorf("app-only scan offered external data: %+v", app.Leftovers)
		}
	}
}

func TestKnownAppDataDoesNotDuplicateNameMatchOrFollowSymlinks(t *testing.T) {
	s, home := fixture(t)
	bundle(t, filepath.Join(home, "Applications", "Editor.app"), "com.microsoft.VSCode", "Code", "Electron")
	put(t, filepath.Join(home, "Library/Application Support/Code/User/settings.json"), 500)
	outside := t.TempDir()
	put(t, filepath.Join(outside, "private-data"), 500)
	if err := os.Symlink(outside, filepath.Join(home, ".vscode")); err != nil {
		t.Fatal(err)
	}
	res, err := walk.Scan(context.Background(), walk.Options{Root: home}, time.Minute, nil)
	if err != nil {
		t.Fatal(err)
	}
	s.Tree = res.Tree
	installed, _ := s.Installed(context.Background())
	for _, app := range installed {
		if app.BundleID != "com.microsoft.VSCode" {
			continue
		}
		if len(app.Leftovers) != 1 || app.Leftovers[0].Path != filepath.Join(home, "Library/Application Support/Code") {
			t.Fatalf("duplicate or symlink data: %+v", app.Leftovers)
		}
	}
}

func TestRelatedAppDataOverlapsAreKeptForBothOwners(t *testing.T) {
	s, home := fixture(t)
	bundle(t, filepath.Join(home, "Applications", "Browser.app"), "com.google.Chrome", "Browser", "Chrome")
	bundle(t, filepath.Join(home, "Applications", "VendorTool.app"), "com.example.VendorTool", "Google", "VendorTool")
	put(t, filepath.Join(home, "Library/Application Support/Google/Chrome/Default/History"), 500)
	res, err := walk.Scan(context.Background(), walk.Options{Root: home}, time.Minute, nil)
	if err != nil {
		t.Fatal(err)
	}
	s.Tree = res.Tree
	installed, _ := s.Installed(context.Background())
	for _, app := range installed {
		if app.BundleID != "com.google.Chrome" && app.BundleID != "com.example.VendorTool" {
			continue
		}
		if len(app.Leftovers) != 1 || !slices.Contains(app.SharedPaths, app.Leftovers[0].Path) {
			t.Errorf("overlapping app claims must be kept: %s data=%+v shared=%q", app.BundleID, app.Leftovers, app.SharedPaths)
		}
	}
}

func TestKnownAppContentsSkipDeniedAndMountedChildren(t *testing.T) {
	s, home := fixture(t)
	bundle(t, filepath.Join(home, "Applications", "Editor.app"), "com.microsoft.VSCode", "Editor", "Electron")
	put(t, filepath.Join(home, ".vscode/extensions/data"), 500)
	put(t, filepath.Join(home, ".vscode/cli/data"), 500)
	res, err := walk.Scan(context.Background(), walk.Options{Root: home}, time.Minute, nil)
	if err != nil {
		t.Fatal(err)
	}
	s.Tree = res.Tree
	for path, flag := range map[string]tree.Flag{".vscode/extensions": tree.FlagDenied, ".vscode/cli": tree.FlagMount} {
		id, ok := s.Tree.Lookup(filepath.Join(home, path))
		if !ok {
			t.Fatal("missing fixture directory")
		}
		s.Tree.Write(func(w *tree.Writer) { w.SetFlags(id, flag) })
	}
	installed, _ := s.Installed(context.Background())
	found := false
	for _, app := range installed {
		if app.BundleID == "com.microsoft.VSCode" {
			found = true
			if len(app.Leftovers) != 0 {
				t.Errorf("offered denied or mounted contents: %+v", app.Leftovers)
			}
		}
	}
	if !found {
		t.Fatal("missing editor")
	}
}
