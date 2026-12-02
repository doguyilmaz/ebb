package apps

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/walk"
)

const hostFixtureID = "01234567-89ab-cdef-0123-456789abcdef"

func TestByHostMatchingSeparatesDomainFromHost(t *testing.T) {
	for _, tc := range []struct {
		entry, id       string
		match, standard bool
	}{
		{"com.example.Editor." + hostFixtureID + ".plist", "com.example.Editor", true, true},
		{"com.example.Editor.helper." + hostFixtureID + ".plist", "com.example.Editor", true, true},
		{"com.editor." + hostFixtureID + ".plist", "com.editor", true, true},
		{"com.editor.other." + hostFixtureID + ".plist", "com.editor", false, true},
		{"com.example.EditorPro." + hostFixtureID + ".plist", "com.example.Editor", false, true},
		{"com.example.Editor.aAbBcCdDeEfF.plist", "com.example.Editor", true, true},
		{"com.example.Editor.UnknownHostID.plist", "com.example.Editor", true, true},
		{"com.example.Editor.work-laptop.plist", "com.example.Editor", true, false},
		{"com.example.Editor.01234567-89ab-cdef-0123-456789abcdeg.plist", "com.example.Editor", true, false},
		{"com.example.Editor.plist", "com.example.Editor", false, false},
		{"com.example.Editor..plist", "com.example.Editor", false, false},
		{"com.example.Editor.." + hostFixtureID + ".plist", "com.example.Editor", false, false},
		{"com.example.Editor." + hostFixtureID + ".plist.backup", "com.example.Editor", false, false},
		{".GlobalPreferences." + hostFixtureID + ".plist", "com.example.Editor", false, false},
	} {
		t.Run(tc.entry+"/"+tc.id, func(t *testing.T) {
			entry := strings.ToLower(tc.entry)
			if got := byHostPreference(entry, strings.ToLower(tc.id), nil); got != tc.match {
				t.Fatalf("match = %v, want %v", got, tc.match)
			}
			_, standard, _ := byHostDomain(entry)
			if standard != tc.standard {
				t.Fatalf("standard host = %v, want %v", standard, tc.standard)
			}
		})
	}
}

func TestRelatedByHostFindsPreferencesAndKeepsUnknownHostSpellings(t *testing.T) {
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	app := catalogueBundle(t, applications, "Editor.app", "com.example.Editor")
	root := filepath.Join(home, "Library", byHostPreferences)
	names := []string{"com.example.Editor." + hostFixtureID + ".plist", "COM.EXAMPLE.EDITOR.AABBCCDDEEFF.PLIST", "com.example.Editor.helper." + hostFixtureID + ".plist", "com.example.Editor.work-laptop.plist"}
	for _, name := range append(slices.Clone(names), "com.example.EditorPro."+hostFixtureID+".plist", "com.example.Editor.plist") {
		put(t, filepath.Join(root, name), 512)
	}
	c := relatedCatalogue(t, applications)
	got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
	if err != nil || !got.Complete || len(got.Locations) != len(names) {
		t.Fatalf("discovery = %+v, %v", got, err)
	}
	for _, location := range got.Locations {
		unknown := strings.Contains(location.Path, "work-laptop")
		if location.Shared || location.Uncertain != unknown || location.Relation != "identifier" || (location.KeptBecause != "") != unknown {
			t.Fatalf("wrong relationship: %+v", location)
		}
		if !slices.Contains(names, filepath.Base(location.Path)) {
			t.Fatalf("unrelated preference: %s", location.Path)
		}
	}
	if err := got.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	put(t, filepath.Join(root, "com.example.Editor.newhelper."+hostFixtureID+".plist"), 128)
	if got.Revalidate(context.Background()) == nil {
		t.Fatal("new matching preference did not retire discovery")
	}
}

func TestRelatedByHostPreservesOtherInstallationsAndHelperDomains(t *testing.T) {
	for _, otherID := range []string{"com.example.Editor", "com.example.Editor.helper"} {
		t.Run(otherID, func(t *testing.T) {
			home := t.TempDir()
			applications := filepath.Join(home, "Applications")
			app := catalogueBundle(t, applications, "Editor.app", "com.example.Editor")
			catalogueBundle(t, applications, "Other.app", otherID)
			path := filepath.Join(home, "Library", byHostPreferences, "com.example.Editor.helper."+hostFixtureID+".plist")
			put(t, path, 512)
			c := relatedCatalogue(t, applications)
			got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
			if err != nil || !got.Complete || len(got.Locations) != 1 || !got.Locations[0].Shared || got.Locations[0].KeptBecause == "" {
				t.Fatalf("other app claim lost: %+v, %v", got, err)
			}
		})
	}
}

func TestRelatedByHostRejectsDirectoriesAndLinks(t *testing.T) {
	for _, kind := range []string{"matching-directory", "matching-link", "linked-byhost", "escaped-preferences"} {
		t.Run(kind, func(t *testing.T) {
			home := t.TempDir()
			applications := filepath.Join(home, "Applications")
			app := catalogueBundle(t, applications, "Editor.app", "com.example.Editor")
			root := filepath.Join(home, "Library", byHostPreferences)
			name := "com.example.Editor." + hostFixtureID + ".plist"
			outside := t.TempDir()
			put(t, filepath.Join(outside, "ByHost", name), 512)
			if err := os.MkdirAll(filepath.Dir(root), 0700); err != nil {
				t.Fatal(err)
			}
			switch kind {
			case "matching-directory":
				put(t, filepath.Join(root, name, "private-data"), 512)
			case "matching-link":
				if err := os.MkdirAll(root, 0700); err != nil {
					t.Fatal(err)
				}
				if err := os.Symlink(filepath.Join(outside, "ByHost", name), filepath.Join(root, name)); err != nil {
					t.Fatal(err)
				}
			case "linked-byhost":
				if err := os.Symlink(filepath.Join(outside, "ByHost"), root); err != nil {
					t.Fatal(err)
				}
			case "escaped-preferences":
				if err := os.Remove(filepath.Dir(root)); err != nil {
					t.Fatal(err)
				}
				if err := os.Symlink(outside, filepath.Dir(root)); err != nil {
					t.Fatal(err)
				}
			}
			c := relatedCatalogue(t, applications)
			got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
			if err != nil || got.Complete || len(got.Locations) != 0 || len(got.Issues) == 0 {
				t.Fatalf("unsafe candidate admitted: %+v, %v", got, err)
			}
			if info, err := os.Stat(filepath.Join(outside, "ByHost", name)); err != nil || info.Size() != 512 {
				t.Fatal("outside fixture changed")
			}
		})
	}
}

func TestSavedInventoryByHostRequiresScannedRegularCanonicalFiles(t *testing.T) {
	home := t.TempDir()
	root := filepath.Join(home, "Library", byHostPreferences)
	canonical := "com.example.Editor." + hostFixtureID + ".plist"
	put(t, filepath.Join(root, canonical), 512)
	put(t, filepath.Join(root, "com.example.Editor.work-laptop.plist"), 512)
	put(t, filepath.Join(root, "com.example.EditorPro."+hostFixtureID+".plist"), 512)
	put(t, filepath.Join(root, "com.example.Editor.folder."+hostFixtureID+".plist", "data"), 512)
	if err := os.Symlink(filepath.Join(root, canonical), filepath.Join(root, "com.example.Editor.link."+hostFixtureID+".plist")); err != nil {
		t.Fatal(err)
	}
	result, err := walk.Scan(context.Background(), walk.Options{Root: home, Threads: 1}, time.Hour, nil)
	if err != nil {
		t.Fatal(err)
	}
	source := Source{Env: &sys.Fake{HomeDir: home, GOOS: "darwin"}, Tree: result.Tree}
	got := source.leftovers(source.entries(context.Background(), []info{{id: "com.example.Editor"}}), "com.example.Editor", []string{"Editor"})
	if len(got) != 1 || got[0].Path != filepath.Join(root, canonical) {
		t.Fatalf("saved inventory: %+v", got)
	}
	if err := os.Mkdir(filepath.Join(home, "Applications"), 0700); err != nil {
		t.Fatal(err)
	}
	appScan, err := walk.Scan(context.Background(), walk.Options{Root: filepath.Join(home, "Applications"), Threads: 1}, time.Hour, nil)
	if err != nil {
		t.Fatal(err)
	}
	source.Tree = appScan.Tree
	if got := source.leftovers(source.entries(context.Background(), []info{{id: "com.example.Editor"}}), "com.example.Editor", nil); len(got) != 0 {
		t.Fatalf("unscanned preferences entered app inventory: %+v", got)
	}
}

func BenchmarkRelatedByHostClaimCheck(b *testing.B) {
	const home = "/Users/example"
	claims := make([]relatedClaim, 8192)
	for i := range claims {
		claims[i] = relatedClaim{id: fmt.Sprintf("com.example.Unrelated%d", i)}
	}
	path := filepath.Join(home, "Library", byHostPreferences, "com.example.Selected."+hostFixtureID+".plist")
	b.ReportAllocs()
	b.ResetTimer()
	for range b.N {
		shared, err := claimedByAnother(context.Background(), home, path, claims)
		if err != nil || shared != nil {
			b.Fatalf("claim check: %v %v", shared, err)
		}
	}
}
