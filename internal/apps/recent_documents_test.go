package apps

import (
	"context"
	"os"
	"path/filepath"
	"slices"
	"testing"
)

func TestRecentDocumentsMatchOnlyExactAppAndKnownFormats(t *testing.T) {
	for _, name := range []string{"com.example.Editor.sfl2", "com.example.Editor.sfl3", "COM.EXAMPLE.EDITOR.sfl4"} {
		if !matchesRecentDocuments(name, "com.example.Editor") {
			t.Fatalf("missed supported list: %s", name)
		}
	}
	for _, name := range []string{"com.example.Editor.helper.sfl3", "com.example.EditorPro.sfl3", "Editor.sfl3", "com.example.Editor.sfl", "com.example.Editor.sfl5", "com.example.Editor.sfl3.backup", "../com.example.Editor.sfl3", "com.apple.LSSharedFileList.RecentDocuments.sfl3"} {
		if matchesRecentDocuments(name, "com.example.Editor") {
			t.Fatalf("unrelated list admitted: %s", name)
		}
	}
}

func TestRecentDocumentsDiscoverySeparatesHistoryWithoutReadingItsContents(t *testing.T) {
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	app := catalogueBundle(t, applications, "Editor.app", "com.example.Editor")
	root := filepath.Join(home, "Library", recentDocumentsDirectory)
	var want []string
	for _, suffix := range []string{".sfl2", ".sfl3", ".sfl4"} {
		path := filepath.Join(root, "com.example.Editor"+suffix)
		put(t, path, 512) // deliberately not a parsed shared-file-list archive
		want = append(want, path)
	}
	for _, name := range []string{"com.example.Editor.helper.sfl3", "com.example.Other.sfl3", "com.example.Editor.sfl5"} {
		put(t, filepath.Join(root, name), 512)
	}
	put(t, filepath.Join(filepath.Dir(root), "com.apple.LSSharedFileList.RecentDocuments.sfl3"), 512)
	catalogue := relatedCatalogue(t, applications)
	result, err := DiscoverRelated(context.Background(), home, relatedBundle(t, catalogue, app), catalogue)
	if err != nil {
		t.Fatal(err)
	}
	var paths []string
	for _, location := range result.Locations {
		if location.Relation != "recent-documents" || location.Uncertain || location.Shared {
			t.Fatalf("history classification: %+v", location)
		}
		paths = append(paths, location.Path)
	}
	if !result.Complete || !slices.Equal(paths, want) {
		t.Fatalf("wrong history scope: %+v", result)
	}
	if err := result.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
}

func TestRecentDocumentsKeepSharedAndRejectLinkedOrDirectoryLists(t *testing.T) {
	for _, kind := range []string{"duplicate-app", "incomplete-catalogue", "symlink", "hardlink", "directory", "linked-parent"} {
		t.Run(kind, func(t *testing.T) {
			home := t.TempDir()
			applications := filepath.Join(home, "Applications")
			app := catalogueBundle(t, applications, "Editor.app", "com.example.Editor")
			root := filepath.Join(home, "Library", recentDocumentsDirectory)
			path := filepath.Join(root, "com.example.Editor.sfl3")
			put(t, path, 512)
			switch kind {
			case "duplicate-app":
				catalogueBundle(t, applications, "Copy.app", "com.example.Editor")
			case "incomplete-catalogue":
				if err := os.Mkdir(filepath.Join(applications, "Unknown.app"), 0700); err != nil {
					t.Fatal(err)
				}
			case "symlink", "hardlink", "directory":
				if err := os.Remove(path); err != nil {
					t.Fatal(err)
				}
				outside := filepath.Join(home, "personal-document")
				put(t, outside, 512)
				var err error
				if kind == "symlink" {
					err = os.Symlink(outside, path)
				} else if kind == "hardlink" {
					err = os.Link(outside, path)
				} else {
					err = os.Mkdir(path, 0700)
				}
				if err != nil {
					t.Fatal(err)
				}
			case "linked-parent":
				moved := root + "-elsewhere"
				if err := os.Rename(root, moved); err != nil {
					t.Fatal(err)
				}
				if err := os.Symlink(moved, root); err != nil {
					t.Fatal(err)
				}
			}
			catalogue := relatedCatalogue(t, applications)
			result, err := DiscoverRelated(context.Background(), home, relatedBundle(t, catalogue, app), catalogue)
			if err != nil {
				t.Fatal(err)
			}
			if kind == "duplicate-app" || kind == "incomplete-catalogue" {
				if len(result.Locations) != 1 || result.Locations[0].KeptBecause == "" || (!result.Locations[0].Shared && !result.Locations[0].Uncertain) {
					t.Fatalf("ambiguous history not protected: %+v", result)
				}
			} else if len(result.Locations) != 0 || result.Complete || len(result.Issues) == 0 {
				t.Fatalf("unsafe history accepted: %+v", result)
			}
		})
	}
}
