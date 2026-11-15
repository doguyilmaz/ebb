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

	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestCatalogueFindsVendorAndChosenAppsWithoutEmbeddedHelpers(t *testing.T) {
	root := t.TempDir()
	first := catalogueBundle(t, root, "First.app", "com.example.Same")
	second := catalogueBundle(t, filepath.Join(root, "Vendor"), "Second.APP", "com.example.Same")
	catalogueBundle(t, filepath.Join(first, "Contents", "Helpers"), "Helper.app", "com.example.Helper")
	catalogueBundle(t, filepath.Join(root, "Vendor", "TooDeep"), "Deep.app", "com.example.Deep")
	chosen := catalogueBundle(t, t.TempDir(), "Chosen.app", "com.example.Chosen")
	alias := filepath.Join(t.TempDir(), "LocationAlias")
	if err := os.Symlink(root, alias); err != nil {
		t.Fatal(err)
	}
	c, err := (CatalogueSource{Directories: []string{root, alias, first}, AdditionalBundles: []string{chosen}}).Read(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	var paths []string
	for _, b := range c.Bundles {
		paths = append(paths, b.Path)
	}
	slices.Sort(paths)
	want := []string{first, second, chosen}
	slices.Sort(want)
	if !c.Complete || !slices.Equal(paths, want) || len(c.Issues) != 0 {
		t.Fatalf("catalogue: %+v", c)
	}
	if err := c.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	if err := c.Proof().Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
}

func TestCatalogueProofDetectsChangedAppsAndRefusesClientEvidence(t *testing.T) {
	for _, change := range []string{"added", "removed", "metadata", "ordinary-file", "public-field", "public-completeness"} {
		t.Run(change, func(t *testing.T) {
			root := t.TempDir()
			path := catalogueBundle(t, root, "First.app", "com.example.First")
			c, err := (CatalogueSource{Directories: []string{root}}).Read(context.Background())
			if err != nil {
				t.Fatal(err)
			}
			proof := c.Proof()
			switch change {
			case "added":
				catalogueBundle(t, root, "New.app", "com.example.New")
			case "removed":
				if err := os.Rename(path, filepath.Join(t.TempDir(), "Moved.app")); err != nil {
					t.Fatal(err)
				}
			case "metadata":
				file := filepath.Join(path, "Contents", "Info.plist")
				if err := os.Chmod(file, 0644); err != nil {
					t.Fatal(err)
				}
			case "ordinary-file":
				if err := os.WriteFile(filepath.Join(root, "unrelated.txt"), []byte("x"), 0600); err != nil {
					t.Fatal(err)
				}
			case "public-field":
				c.Bundles[0].Name = "tampered"
			case "public-completeness":
				c.Complete = false
			}
			if err := c.Revalidate(context.Background()); (err == nil) != (change == "ordinary-file") {
				t.Fatalf("catalogue validation: %v", err)
			}
			if change == "public-field" || change == "public-completeness" {
				if c.Proof().Revalidate(context.Background()) == nil {
					t.Fatal("modified catalogue produced proof")
				}
				if err := proof.Revalidate(context.Background()); err != nil {
					t.Fatal("public mutation changed previously owned proof", err)
				}
			} else if err := proof.Revalidate(context.Background()); (err == nil) != (change == "ordinary-file") {
				t.Fatalf("proof validation: %v", err)
			}
		})
	}
	if (Catalogue{}).Proof().Complete() || (CatalogueProof{}).Revalidate(context.Background()) == nil {
		t.Fatal("zero proof accepted")
	}
	c, err := (CatalogueSource{Directories: []string{t.TempDir()}}).Read(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	encoded, err := json.Marshal(c)
	if err != nil {
		t.Fatal(err)
	}
	var decoded Catalogue
	if err := json.Unmarshal(encoded, &decoded); err != nil {
		t.Fatal(err)
	}
	if decoded.Revalidate(context.Background()) == nil || decoded.Proof().Revalidate(context.Background()) == nil {
		t.Fatal("JSON became catalogue authority")
	}
}

func TestCatalogueMissingRootsInvalidBundlesAndCancellation(t *testing.T) {
	root := t.TempDir()
	valid := catalogueBundle(t, root, "Valid.app", "com.example.Valid")
	broken := filepath.Join(root, "Broken.app")
	if err := os.Mkdir(broken, 0700); err != nil {
		t.Fatal(err)
	}
	c, err := (CatalogueSource{Directories: []string{root, filepath.Join(t.TempDir(), "Missing")}}).Read(context.Background())
	if err != nil || c.Complete || len(c.Bundles) != 1 || c.Bundles[0].Path != valid || len(c.Issues) != 1 {
		t.Fatalf("partial catalogue: %+v %v", c, err)
	}
	if c.Proof().Complete() {
		t.Fatal("partial proof became complete")
	}
	if err := c.Proof().Revalidate(context.Background()); err != nil {
		t.Fatal("stable partial proof", err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := (CatalogueSource{Directories: []string{root}}).Read(ctx); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancellation: %v", err)
	}
	for _, source := range []CatalogueSource{{Directories: make([]string, 65)}, {AdditionalBundles: make([]string, 65)}, {Directories: []string{"/bad\x00path"}}, {Directories: []string{"/bad\xffpath"}}} {
		if _, err := source.Read(context.Background()); err == nil {
			t.Fatal("unbounded or invalid source accepted")
		}
	}
}

func TestCatalogueRetainsOwnedRecipeAndSandboxLocations(t *testing.T) {
	home := t.TempDir()
	env := &sys.Fake{HomeDir: home, Envs: map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"}}
	source := DefaultCatalogueSource(env)
	want := []string{filepath.Join(home, "Applications"), filepath.Join(home, "Desktop"), filepath.Join(home, "Downloads")}
	if !slices.Equal(source.Directories, want) {
		t.Fatalf("sandbox escaped fixture: %v", source)
	}
	path := catalogueBundle(t, source.Directories[0], "Example.app", "com.example.Example")
	c, err := source.Read(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	proof := c.Proof()
	source.Directories[0] = "/missing"
	c.Locations[0] = "/another"
	if err := proof.Revalidate(context.Background()); err != nil {
		t.Fatal("recipe was borrowed from caller", err)
	}
	if len(c.Bundles) != 1 || c.Bundles[0].Path != path {
		t.Fatalf("catalogue: %+v", c)
	}
}

func TestCatalogueBoundsReturnedIssuesAndFolderEnumeration(t *testing.T) {
	root := t.TempDir()
	for i := range 140 {
		if err := os.Mkdir(filepath.Join(root, fmtCatalogueName(i)), 0700); err != nil {
			t.Fatal(err)
		}
	}
	c, err := (CatalogueSource{Directories: []string{root}}).Read(context.Background())
	if err != nil || c.Complete || len(c.Bundles) != 0 || len(c.Issues) != 128 {
		t.Fatalf("issue bound: %d %v %v", len(c.Issues), c.Complete, err)
	}
	root = t.TempDir()
	for i := range 1025 {
		if err := os.Mkdir(filepath.Join(root, strings.TrimSuffix(fmtCatalogueName(i), ".app")), 0700); err != nil {
			t.Fatal(err)
		}
	}
	c, err = (CatalogueSource{Directories: []string{root}}).Read(context.Background())
	if err != nil || c.Complete || !slices.ContainsFunc(c.Issues, func(issue CatalogueIssue) bool { return strings.Contains(issue.Message, "folder limit") }) {
		t.Fatalf("folder bound: %+v %v", c, err)
	}
}

func BenchmarkMetadataCatalogue(b *testing.B) {
	root := b.TempDir()
	for i := range 64 {
		catalogueBundle(b, root, fmtCatalogueName(i), "com.example.Catalogue")
	}
	source := CatalogueSource{Directories: []string{root}}
	b.ReportAllocs()
	b.ResetTimer()
	for range b.N {
		c, err := source.Read(context.Background())
		if err != nil || !c.Complete || len(c.Bundles) != 64 {
			b.Fatalf("catalogue: %d %v %v", len(c.Bundles), c.Complete, err)
		}
	}
}

func fmtCatalogueName(i int) string { return fmt.Sprintf("Example-%04d.app", i) }
