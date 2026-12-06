package apps

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"testing"
)

func presenceCatalogue(t testing.TB, source CatalogueSource) Catalogue {
	t.Helper()
	c, err := source.Read(context.Background())
	if err != nil || !c.Complete {
		t.Fatalf("owned complete presence read: %v %+v", err, c.Issues)
	}
	return c
}

func presenceSnapshot(t testing.TB, catalogue Catalogue) PresenceObservation {
	t.Helper()
	value, err := catalogue.ObservePresence()
	if err != nil {
		t.Fatal(err)
	}
	return value
}

func TestCataloguePresenceDistinguishesMovesCopiesUpdatesAndScopedAbsence(t *testing.T) {
	for _, kind := range []string{"unchanged", "updated", "replaced", "moved", "other-copy", "missing", "root-missing", "root-replaced", "file", "link"} {
		t.Run(kind, func(t *testing.T) {
			root := filepath.Join(t.TempDir(), "Applications")
			path := catalogueBundle(t, root, "Studio.app", "com.example.Studio")
			source := CatalogueSource{Directories: []string{root}}
			prior := presenceSnapshot(t, presenceCatalogue(t, source))
			outside := t.TempDir()
			moved := filepath.Join(outside, "Studio.app")
			must := func(err error) {
				t.Helper()
				if err != nil {
					t.Fatal(err)
				}
			}
			switch kind {
			case "updated":
				must(os.Chmod(filepath.Join(path, "Contents", "Info.plist"), 0o644))
			case "replaced", "other-copy", "missing", "file", "link":
				must(os.Rename(path, moved)) // retain old inode so it cannot be reused
				switch kind {
				case "replaced":
					catalogueBundle(t, root, "Studio.app", "com.example.Studio")
				case "other-copy":
					catalogueBundle(t, root, "Another Copy.app", "COM.EXAMPLE.STUDIO")
				case "file":
					must(os.WriteFile(path, []byte("not a bundle"), 0o600))
				case "link":
					must(os.Symlink(moved, path))
				}
			case "moved":
				must(os.Rename(path, filepath.Join(root, "Renamed.app")))
			case "root-missing", "root-replaced":
				must(os.Rename(root, filepath.Join(outside, "Old Applications")))
				if kind == "root-replaced" {
					must(os.Mkdir(root, 0o700))
				}
			}
			changes, err := prior.Compare(context.Background(), presenceCatalogue(t, source))
			if err != nil {
				t.Fatal(err)
			}
			if kind == "unchanged" {
				if len(changes) != 0 {
					t.Fatalf("unchanged apps: %+v", changes)
				}
				return
			}
			want := kind
			if kind == "root-missing" || kind == "root-replaced" || kind == "file" || kind == "link" {
				want = "unavailable"
			}
			if len(changes) != 1 || changes[0].Kind != want || changes[0].Before.Path != path {
				t.Fatalf("%s: %+v", want, changes)
			}
			if (changes[0].After != nil) != (want == "updated" || want == "replaced" || want == "moved" || want == "other-copy") {
				t.Fatal("observation supplied unrelated newer metadata")
			}
		})
	}
}

func TestCataloguePresenceRejectsPartialUnownedChangedRecipeAndCancellation(t *testing.T) {
	root := t.TempDir()
	path := catalogueBundle(t, root, "Studio.app", "com.example.Studio")
	source := CatalogueSource{Directories: []string{root}}
	owned := presenceCatalogue(t, source)
	prior := presenceSnapshot(t, owned)
	data, err := json.Marshal(owned)
	if err != nil {
		t.Fatal(err)
	}
	var decoded Catalogue
	if err := json.Unmarshal(data, &decoded); err != nil {
		t.Fatal(err)
	}
	if _, err := decoded.ObservePresence(); err == nil {
		t.Fatal("public catalogue minted history")
	}
	if _, err := prior.Compare(context.Background(), decoded); err == nil {
		t.Fatal("public catalogue established absence")
	}
	if _, err := (PresenceObservation{}).Compare(context.Background(), owned); err == nil {
		t.Fatal("zero history accepted")
	}
	encoded, err := json.Marshal(prior)
	if err != nil {
		t.Fatal(err)
	}
	var publicHistory PresenceObservation
	if err := json.Unmarshal(encoded, &publicHistory); err != nil {
		t.Fatal(err)
	}
	if _, err := publicHistory.Compare(context.Background(), owned); err == nil {
		t.Fatal("JSON history accepted")
	}
	changed := presenceCatalogue(t, CatalogueSource{Directories: []string{root, t.TempDir()}})
	if _, err := prior.Compare(context.Background(), changed); err == nil {
		t.Fatal("changed locations established absence")
	}
	if err := os.Mkdir(filepath.Join(root, "Broken.app"), 0o700); err != nil {
		t.Fatal(err)
	}
	partial, err := source.Read(context.Background())
	if err != nil || partial.Complete {
		t.Fatalf("partial fixture: %v", err)
	}
	if _, err := partial.ObservePresence(); err == nil {
		t.Fatal("partial history accepted")
	}
	if _, err := prior.Compare(context.Background(), partial); err == nil {
		t.Fatal("partial read established absence")
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := prior.Compare(ctx, owned); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancellation: %v", err)
	}
	// A historical snapshot keeps its own recipe and values, not caller slices.
	owned.Bundles[0].Name = "rewritten"
	owned.Locations[0] = "/rewritten"
	source.Directories[0] = "/another-recipe"
	if err := os.Rename(path, filepath.Join(t.TempDir(), "Moved.app")); err != nil {
		t.Fatal(err)
	}
	if err := os.Remove(filepath.Join(root, "Broken.app")); err != nil {
		t.Fatal(err)
	}
	changes, err := prior.Compare(context.Background(), presenceCatalogue(t, CatalogueSource{Directories: []string{root}}))
	if err != nil || len(changes) != 1 || changes[0].Kind != "missing" || changes[0].Before.Name == "rewritten" {
		t.Fatalf("historical snapshot was borrowed: %+v %v", changes, err)
	}
}

func TestCataloguePresenceDoesNotInferAbsenceForDirectAppOnlyRecipe(t *testing.T) {
	root := t.TempDir()
	path := catalogueBundle(t, root, "Studio.app", "com.example.Studio")
	source := CatalogueSource{Directories: []string{path}}
	prior := presenceSnapshot(t, presenceCatalogue(t, source))
	if err := os.Rename(path, filepath.Join(t.TempDir(), "Moved.app")); err != nil {
		t.Fatal(err)
	}
	current, err := source.Read(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if _, err := prior.Compare(context.Background(), current); err == nil {
		t.Fatal("unobserved parent established absence")
	}
}

func TestCataloguePresenceRetargetedParentAndTamperedMetadataStayUncertain(t *testing.T) {
	root := t.TempDir()
	catalogueBundle(t, root, "Studio.app", "com.example.Studio")
	alias := filepath.Join(t.TempDir(), "Applications")
	if err := os.Symlink(root, alias); err != nil {
		t.Fatal(err)
	}
	source := CatalogueSource{Directories: []string{alias}}
	prior := presenceSnapshot(t, presenceCatalogue(t, source))
	if err := os.Remove(alias); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(t.TempDir(), alias); err != nil {
		t.Fatal(err)
	}
	current := presenceCatalogue(t, source)
	changes, err := prior.Compare(context.Background(), current)
	if err != nil || len(changes) != 1 || changes[0].Kind != "unavailable" {
		t.Fatalf("redirected parent became a disappearance: %+v %v", changes, err)
	}
	for _, tamper := range []string{"tag", "metadata", "completeness"} {
		t.Run(tamper, func(t *testing.T) {
			owned := presenceCatalogue(t, CatalogueSource{Directories: []string{root}})
			baseline := presenceSnapshot(t, owned)
			switch tamper {
			case "tag":
				owned.Revision = "public-hint"
			case "metadata":
				owned.Bundles[0].Name = "changed-public-name"
			case "completeness":
				owned.Complete = false
			}
			if _, err := owned.ObservePresence(); err == nil {
				t.Fatal("altered public observation minted history")
			}
			if _, err := baseline.Compare(context.Background(), owned); err == nil {
				t.Fatal("altered public observation established presence")
			}
		})
	}
}

func BenchmarkCataloguePresenceComparison(b *testing.B) {
	root := b.TempDir()
	for i := range 64 {
		catalogueBundle(b, root, fmtCatalogueName(i), "com.example.Catalogue")
	}
	catalogue := presenceCatalogue(b, CatalogueSource{Directories: []string{root}})
	prior := presenceSnapshot(b, catalogue)
	b.ReportAllocs()
	b.ResetTimer()
	for range b.N {
		changes, err := prior.Compare(context.Background(), catalogue)
		if err != nil || len(changes) != 0 {
			b.Fatalf("stable comparison: %v", err)
		}
	}
}
