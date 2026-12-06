package apps

import (
	"context"
	"os"
	"path/filepath"
	"testing"
)

func TestByHostInspectionKeepsAmbiguityAndOnlyAdmitsExactMeasuredFiles(t *testing.T) {
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	app := catalogueBundle(t, applications, "Editor.app", "com.example.Editor")
	catalogueBundle(t, applications, "Helper.app", "com.example.Editor.helper")
	root := filepath.Join(home, "Library", byHostPreferences)
	owned := filepath.Join(root, "com.example.Editor."+hostFixtureID+".plist")
	shared := filepath.Join(root, "com.example.Editor.helper."+hostFixtureID+".plist")
	uncertain := filepath.Join(root, "com.example.Editor.work-laptop.plist")
	for _, path := range []string{owned, shared, uncertain} {
		put(t, path, 512)
	}
	c := relatedCatalogue(t, applications)
	i, err := InspectApplication(context.Background(), InspectionOptions{Home: home, Threads: 1}, relatedBundle(t, c, app), c, nil)
	if err != nil {
		t.Fatal(err)
	}
	for _, location := range i.Summary().Locations {
		if location.Path == shared || location.Path == uncertain {
			if location.State != "kept" || location.Bytes != nil || location.Reason == "" {
				t.Fatalf("unproven preference measured: %+v", location)
			}
		}
	}
	selected, scopes, err := i.Selection([]string{owned})
	if err != nil || len(scopes) != 1 || len(selected.Leftovers) != 1 || selected.Leftovers[0].Path != owned {
		t.Fatalf("exact preference selection: %+v %d %v", selected, len(scopes), err)
	}
	for _, path := range []string{root, filepath.Dir(root), shared, uncertain, filepath.Join(root, "com.example.Editor.unmeasured."+hostFixtureID+".plist")} {
		if _, _, err := i.Selection([]string{path}); err == nil {
			t.Fatalf("unmeasured or protected path admitted: %s", path)
		}
	}
	if err := i.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(owned, []byte("changed preferences"), 0600); err != nil {
		t.Fatal(err)
	}
	if i.Revalidate(context.Background()) == nil {
		t.Fatal("changed preference retained an old measured proof")
	}
}
