package apps

import (
	"context"
	"os"
	"path/filepath"
	"testing"
)

func TestNativeHostInspectionSelectionIsExactAndSummaryCannotChangeProof(t *testing.T) {
	home, app, program, manifest := nativeHostFixture(t)
	c := relatedCatalogue(t, filepath.Join(home, "Applications"))
	i, err := InspectApplication(context.Background(), InspectionOptions{Home: home, Threads: 1}, relatedBundle(t, c, app), c, nil)
	if err != nil {
		t.Fatal(err)
	}
	selected, scopes, err := i.Selection([]string{manifest})
	if err != nil || len(scopes) != 1 || len(selected.Leftovers) != 1 || selected.Leftovers[0].Path != manifest {
		t.Fatalf("exact review: %+v %v", selected, err)
	}
	for _, invalid := range []string{filepath.Dir(manifest), program, manifest + ".sibling"} {
		if _, _, err := i.Selection([]string{invalid}); err == nil {
			t.Fatalf("broadened review to %s", invalid)
		}
	}
	report := i.Summary()
	for _, location := range report.Locations {
		if location.NativeHost != nil {
			location.NativeHost.Program = "/forged"
		}
	}
	if err := i.Revalidate(context.Background()); err != nil {
		t.Fatalf("report mutated private proof: %v", err)
	}
	for _, location := range i.Summary().Locations {
		if location.NativeHost != nil && location.NativeHost.Program != program {
			t.Fatal("report aliases private reference")
		}
	}
	if err := os.WriteFile(manifest, []byte(`{}`), 0600); err != nil {
		t.Fatal(err)
	}
	if err := i.Revalidate(context.Background()); err == nil {
		t.Fatal("changed manifest retained authority")
	}
}

func TestNativeHostDiscoveryBindsCanonicalHomeAndCancellation(t *testing.T) {
	home, app, _, manifest := nativeHostFixture(t)
	alias := filepath.Join(t.TempDir(), "Home")
	if err := os.Symlink(home, alias); err != nil {
		t.Fatal(err)
	}
	c := relatedCatalogue(t, filepath.Join(home, "Applications"))
	got, err := DiscoverRelated(context.Background(), alias, relatedBundle(t, c, app), c)
	if err != nil || len(got.Locations) != 1 || got.Locations[0].Path != filepath.Join(alias, nativeHostRegistries[0].relative, filepath.Base(manifest)) {
		t.Fatalf("canonical home: %+v %v", got, err)
	}
	if err := got.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := DiscoverRelated(ctx, home, relatedBundle(t, c, app), c); err != context.Canceled {
		t.Fatalf("cancellation: %v", err)
	}
}
