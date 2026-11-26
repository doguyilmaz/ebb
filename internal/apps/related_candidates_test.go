package apps

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
)

func relatedCatalogue(t *testing.T, directories ...string) Catalogue {
	t.Helper()
	c, err := (CatalogueSource{Directories: directories}).Read(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func relatedBundle(t *testing.T, c Catalogue, path string) Bundle {
	t.Helper()
	for _, b := range c.Bundles {
		if b.Path == path {
			return b
		}
	}
	t.Fatal("fixture app is missing from its catalogue")
	return Bundle{}
}

func TestRelatedDiscoveryUsesExactPlacesAndKeepsGroupData(t *testing.T) {
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	path := catalogueBundle(t, applications, "Notely.APP", "com.example.Notely")
	catalogueBundle(t, applications, "NotelyPro.app", "com.example.NotelyPro")
	for _, relative := range []string{"Library/Application Support/Notely/data", "Library/Caches/COM.EXAMPLE.NOTELY/cache", "Library/Containers/com.example.Notely/Data/blob", "Library/Group Containers/ABCDE12345.com.example.Notely.shared/blob", "Library/Saved Application State/com.example.Notely.savedstate/data", "Library/Preferences/com.example.Notely.plist", "Library/Preferences/com.example.Notely.helper.plist", "Library/LaunchAgents/com.example.Notely.helper.plist", "Library/Preferences/com.example.NotelyPro.plist", "Library/Caches/com.example.NotelyPro/cache"} {
		put(t, filepath.Join(home, relative), 512)
	}
	c := relatedCatalogue(t, applications)
	got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, path), c)
	if err != nil {
		t.Fatal(err)
	}
	want := []string{"Library/Application Support/Notely", "Library/Caches/COM.EXAMPLE.NOTELY", "Library/Containers/com.example.Notely", "Library/Group Containers/ABCDE12345.com.example.Notely.shared", "Library/LaunchAgents/com.example.Notely.helper.plist", "Library/Preferences/com.example.Notely.helper.plist", "Library/Preferences/com.example.Notely.plist", "Library/Saved Application State/com.example.Notely.savedstate"}
	slices.Sort(want)
	var paths []string
	for _, location := range got.Locations {
		relative, err := filepath.Rel(home, location.Path)
		if err != nil {
			t.Fatal(err)
		}
		paths = append(paths, relative)
		group := strings.Contains(relative, "Group Containers/")
		uncheckedAgent := strings.HasPrefix(relative, "Library/LaunchAgents/")
		if location.Shared != group || location.Uncertain != uncheckedAgent || (uncheckedAgent && location.KeptBecause == "") {
			t.Fatalf("ownership classification: %+v", location)
		}
		if strings.Contains(relative, "Application Support/") && location.Relation != "name" {
			t.Fatalf("name match became identifier evidence: %+v", location)
		}
	}
	if !got.Complete || !slices.Equal(paths, want) || len(got.Issues) != 0 {
		t.Fatalf("discovery: %+v", got)
	}
	if err := got.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	encoded, err := json.Marshal(got)
	if err != nil {
		t.Fatal(err)
	}
	var fields map[string]json.RawMessage
	if err := json.Unmarshal(encoded, &fields); err != nil {
		t.Fatal(err)
	}
	if len(fields) != 2 || fields["locations"] == nil || fields["complete"] == nil || strings.Contains(string(encoded), `"bytes"`) {
		t.Fatalf("unmeasured evidence invented sizes or exposed private state: %s", encoded)
	}
}

func TestRelatedDiscoveryPreservesDuplicateAppAndOverlappingClaims(t *testing.T) {
	for _, kind := range []string{"duplicate-id", "known-child", "known-parent"} {
		t.Run(kind, func(t *testing.T) {
			home := t.TempDir()
			applications := filepath.Join(home, "Applications")
			var path, target, other string
			matchKind := "same-identifier"
			switch kind {
			case "duplicate-id":
				path = catalogueBundle(t, applications, "Notely.app", "com.example.Notely")
				other = catalogueBundle(t, applications, "Copy.app", "com.example.Notely")
				target = filepath.Join(home, "Library/Application Support/Notely")
			case "known-child":
				path = catalogueBundle(t, applications, "Google.app", "com.example.Vendor")
				other = catalogueBundle(t, applications, "Browser.app", "com.google.Chrome")
				matchKind = "documented-overlap"
				target = filepath.Join(home, "Library/Application Support/Google")
			case "known-parent":
				path = catalogueBundle(t, applications, "Browser.app", "com.google.Chrome")
				other = catalogueBundle(t, applications, "Google.app", "com.example.Vendor")
				matchKind = "location-rule"
				target = filepath.Join(home, "Library/Application Support/Google/Chrome")
			}
			put(t, filepath.Join(target, "data"), 512)
			c := relatedCatalogue(t, applications)
			got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, path), c)
			if err != nil {
				t.Fatal(err)
			}
			index := slices.IndexFunc(got.Locations, func(location RelatedLocation) bool { return location.Path == target })
			if !got.Complete || index < 0 || !got.Locations[index].Shared || got.Locations[index].KeptBecause == "" {
				t.Fatalf("overlap not kept: %+v", got)
			}
			match := got.Locations[index].OtherApplication
			if match == nil || *match != *applicationMatch(relatedBundle(t, c, other), matchKind) {
				t.Fatalf("overlapping app evidence: %+v", match)
			}
		})
	}
}

func TestSharedMatchBudgetNeverDropsProtection(t *testing.T) {
	out := RelatedCandidates{matchEvidenceBytes: 128 << 10}
	location := RelatedLocation{}
	out.recordSharedMatch(&location, &RelatedApplicationMatch{Name: "Other copy", Path: "/Other.app", Kind: "same-identifier"})
	if !location.Shared || location.OtherApplication != nil {
		t.Fatalf("oversized optional evidence changed protection: %+v", location)
	}
}

func TestRelatedDiscoveryUsesDocumentedDefaultsWithoutVendorPrefixGuesses(t *testing.T) {
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	path := catalogueBundle(t, applications, "Editor.app", "com.microsoft.VSCode")
	for _, relative := range []string{".vscode/extensions/data", ".vscode/argv.json", ".vscode-shared/data", ".vscode-insiders/data", "Library/Application Support/Code/User/settings.json"} {
		put(t, filepath.Join(home, relative), 512)
	}
	c := relatedCatalogue(t, applications)
	got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, path), c)
	if err != nil {
		t.Fatal(err)
	}
	want := []string{filepath.Join(home, ".vscode/argv.json"), filepath.Join(home, ".vscode/extensions"), filepath.Join(home, ".vscode-shared"), filepath.Join(home, "Library/Application Support/Code")}
	slices.Sort(want)
	var paths []string
	for _, location := range got.Locations {
		paths = append(paths, location.Path)
		if location.Relation != "documented" || location.Shared != (location.Path == filepath.Join(home, ".vscode-shared")) {
			t.Fatalf("documented classification: %+v", location)
		}
	}
	if !got.Complete || !slices.Equal(paths, want) {
		t.Fatalf("documented defaults: %+v", got)
	}
	lookalike := catalogueBundle(t, applications, "Lookalike.app", "com.microsoft.VSCode.Other")
	c = relatedCatalogue(t, applications)
	got, err = DiscoverRelated(context.Background(), home, relatedBundle(t, c, lookalike), c)
	if err != nil || len(got.Locations) != 0 {
		t.Fatalf("lookalike gained defaults: %+v %v", got, err)
	}
}

func TestRelatedDiscoverySeparatesIncompleteCatalogueFromKnownSharing(t *testing.T) {
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	path := catalogueBundle(t, applications, "Notely.app", "com.example.Notely")
	if err := os.Mkdir(filepath.Join(applications, "UnreadableIdentity.app"), 0700); err != nil {
		t.Fatal(err)
	}
	put(t, filepath.Join(home, "Library/Preferences/com.example.Notely.plist"), 512)
	c := relatedCatalogue(t, applications)
	got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, path), c)
	if err != nil || !got.Complete || len(got.Locations) != 1 || got.Locations[0].Shared || !got.Locations[0].Uncertain || got.Locations[0].KeptBecause == "" {
		t.Fatalf("incomplete catalogue pretended to prove sharing: %+v %v", got, err)
	}
	if err := got.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
}

func TestRelatedCandidateProofBindsMembershipWithoutInventingContentEvidence(t *testing.T) {
	for _, change := range []string{"new-match", "removed-match", "ordinary-sibling", "contents", "catalogue-app", "public-location", "public-flags", "public-complete"} {
		t.Run(change, func(t *testing.T) {
			home := t.TempDir()
			applications := filepath.Join(home, "Applications")
			path := catalogueBundle(t, applications, "Notely.app", "com.example.Notely")
			data := filepath.Join(home, "Library/Preferences/com.example.Notely.plist")
			put(t, data, 512)
			c := relatedCatalogue(t, applications)
			got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, path), c)
			if err != nil {
				t.Fatal(err)
			}
			switch change {
			case "new-match":
				put(t, filepath.Join(home, "Library/Preferences/com.example.Notely.new.plist"), 512)
			case "removed-match":
				if err := os.Remove(data); err != nil {
					t.Fatal(err)
				}
			case "ordinary-sibling":
				put(t, filepath.Join(home, "Library/Preferences/unrelated.plist"), 512)
			case "contents":
				put(t, data, 1024)
			case "catalogue-app":
				catalogueBundle(t, applications, "New.app", "com.example.New")
			case "public-location":
				got.Locations[0].Path = filepath.Join(home, "unrelated")
			case "public-flags":
				got.Locations[0].Shared = true
			case "public-complete":
				got.Complete = false
			}
			err = got.Revalidate(context.Background())
			wantValid := change == "ordinary-sibling" || change == "contents"
			if (err == nil) != wantValid {
				t.Fatalf("candidate validation %s: %v", change, err)
			}
		})
	}
}

func TestRelatedDiscoveryRefusesClientEvidenceAndReplacedHome(t *testing.T) {
	root := t.TempDir()
	home := filepath.Join(root, "Home")
	if err := os.Mkdir(home, 0700); err != nil {
		t.Fatal(err)
	}
	applications := t.TempDir()
	path := catalogueBundle(t, applications, "Notely.app", "com.example.Notely")
	data := "Library/Preferences/com.example.Notely.plist"
	put(t, filepath.Join(home, data), 512)
	c := relatedCatalogue(t, applications)
	bundle := relatedBundle(t, c, path)
	got, err := DiscoverRelated(context.Background(), home, bundle, c)
	if err != nil {
		t.Fatal(err)
	}
	encoded, err := json.Marshal(got)
	if err != nil {
		t.Fatal(err)
	}
	var decoded RelatedCandidates
	if err := json.Unmarshal(encoded, &decoded); err != nil {
		t.Fatal(err)
	}
	if decoded.Revalidate(context.Background()) == nil || (RelatedCandidates{}).Revalidate(context.Background()) == nil {
		t.Fatal("client evidence accepted")
	}
	if _, err := DiscoverRelated(context.Background(), home, Bundle{Name: bundle.Name, Path: bundle.Path, BundleID: bundle.BundleID}, c); err == nil {
		t.Fatal("unstamped app accepted")
	}
	c.Bundles[0].Name = "tampered"
	if _, err := DiscoverRelated(context.Background(), home, bundle, c); err == nil {
		t.Fatal("modified catalogue accepted")
	}
	if err := os.Rename(home, filepath.Join(root, "PreviousHome")); err != nil {
		t.Fatal(err)
	}
	put(t, filepath.Join(home, data), 512)
	if got.Revalidate(context.Background()) == nil {
		t.Fatal("same candidate names hid a replaced home")
	}
}

func TestRelatedDiscoverySkipsLinksAndBoundsCandidatesAndIssues(t *testing.T) {
	for _, kind := range []string{"candidate-links", "outside-library", "candidate-limit"} {
		t.Run(kind, func(t *testing.T) {
			home := t.TempDir()
			applications := filepath.Join(home, "Applications")
			path := catalogueBundle(t, applications, "Notely.app", "com.example.Notely")
			outside := t.TempDir()
			put(t, filepath.Join(outside, "Preferences/com.example.Notely.plist"), 512)
			switch kind {
			case "candidate-links":
				dir := filepath.Join(home, "Library/Preferences")
				if err := os.MkdirAll(dir, 0700); err != nil {
					t.Fatal(err)
				}
				for i := range 140 {
					if err := os.Symlink(outside, filepath.Join(dir, fmt.Sprintf("com.example.Notely.%03d.plist", i))); err != nil {
						t.Fatal(err)
					}
				}
			case "outside-library":
				if err := os.Symlink(outside, filepath.Join(home, "Library")); err != nil {
					t.Fatal(err)
				}
			case "candidate-limit":
				for i := range 513 {
					put(t, filepath.Join(home, "Library/Preferences", fmt.Sprintf("com.example.Notely.%03d.plist", i)), 512)
				}
			}
			c := relatedCatalogue(t, applications)
			got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, path), c)
			if err != nil || got.Complete {
				t.Fatalf("unread/limited discovery presented as complete: %+v %v", got, err)
			}
			if kind == "candidate-limit" {
				if len(got.Locations) != 512 {
					t.Fatalf("candidate limit: %d", len(got.Locations))
				}
			} else if len(got.Locations) != 0 {
				t.Fatalf("followed links: %+v", got.Locations)
			}
			if kind == "candidate-links" && len(got.Issues) != 128 {
				t.Fatalf("issue limit: %d", len(got.Issues))
			}
			if _, err := os.Stat(filepath.Join(outside, "Preferences/com.example.Notely.plist")); err != nil {
				t.Fatal("outside data changed", err)
			}
		})
	}
}

func TestRelatedDiscoveryCancellationAndHomeBounds(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := DiscoverRelated(ctx, "/missing", Bundle{}, Catalogue{}); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancellation: %v", err)
	}
	home := t.TempDir()
	path := catalogueBundle(t, home, "Notely.app", "com.example.Notely")
	c := relatedCatalogue(t, home)
	bundle := relatedBundle(t, c, path)
	for _, bad := range []string{"relative", "/tmp/../bad", "/bad\x00path", "/bad\xffpath", "/" + strings.Repeat("a", 4096)} {
		if _, err := DiscoverRelated(context.Background(), bad, bundle, c); err == nil {
			t.Fatalf("invalid home accepted: %q", bad)
		}
	}
}

func TestRelatedDiscoveryRecognizesAnOwnedChosenParentAlias(t *testing.T) {
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	path := catalogueBundle(t, applications, "Notely.app", "com.example.Notely")
	put(t, filepath.Join(home, "Library/Preferences/com.example.Notely.plist"), 512)
	c := relatedCatalogue(t, applications)
	alias := filepath.Join(t.TempDir(), "ChosenLocation")
	if err := os.Symlink(applications, alias); err != nil {
		t.Fatal(err)
	}
	chosen, err := ReadBundle(context.Background(), filepath.Join(alias, filepath.Base(path)))
	if err != nil {
		t.Fatal(err)
	}
	got, err := DiscoverRelated(context.Background(), home, chosen, c)
	if err != nil || !got.Complete || len(got.Locations) != 1 {
		t.Fatalf("owned alias not recognized: %+v %v", got, err)
	}
	if err := got.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
}

func BenchmarkRelatedClaimCheck(b *testing.B) {
	const home = "/Users/example"
	claims := make([]relatedClaim, 8192)
	for i := range claims {
		claims[i] = relatedClaim{id: fmt.Sprintf("com.example.Unrelated%d", i), names: []string{fmt.Sprintf("Unrelated%d", i)}}
	}
	ctx := context.Background()
	path := home + "/Library/Caches/com.example.Selected"
	b.ReportAllocs()
	b.ResetTimer()
	for range b.N {
		shared, err := claimedByAnother(ctx, home, path, claims)
		if err != nil || shared != nil {
			b.Fatalf("claim check: %v %v", shared, err)
		}
	}
}

func TestRelatedDiscoverySupportsHomeAliasWithoutFollowingLibraryEscapes(t *testing.T) {
	realHome := t.TempDir()
	applications := filepath.Join(realHome, "Applications")
	path := catalogueBundle(t, applications, "Notely.app", "com.example.Notely")
	data := "Library/Preferences/com.example.Notely.plist"
	put(t, filepath.Join(realHome, data), 512)
	home := filepath.Join(t.TempDir(), "HomeAlias")
	if err := os.Symlink(realHome, home); err != nil {
		t.Fatal(err)
	}
	c := relatedCatalogue(t, applications)
	got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, path), c)
	if err != nil || !got.Complete || len(got.Locations) != 1 || got.Locations[0].Path != filepath.Join(home, data) {
		t.Fatalf("home alias: %+v %v", got, err)
	}
	if err := got.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	other := t.TempDir()
	put(t, filepath.Join(other, data), 512)
	if err := os.Remove(home); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(other, home); err != nil {
		t.Fatal(err)
	}
	if got.Revalidate(context.Background()) == nil {
		t.Fatal("redirected home alias retained previous evidence")
	}
}
