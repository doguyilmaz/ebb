package apps

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"testing"
)

func TestPrivateInspectionCanReviewDownloadedAppleBundleWithoutChangingLegacyPolicy(t *testing.T) {
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	path := catalogueBundle(t, applications, "Developer.app", "com.apple.exampleDeveloper")
	data := filepath.Join(home, "Library", "Preferences", "com.apple.exampleDeveloper.plist")
	put(t, data, 512)
	c := relatedCatalogue(t, applications)
	bundle := relatedBundle(t, c, path)
	if !bundle.Apple || bundle.SystemProtected {
		t.Fatalf("downloaded Apple metadata: %+v", bundle)
	}
	i, err := InspectApplication(context.Background(), InspectionOptions{Home: home, Threads: 1}, bundle, c, nil)
	if err != nil {
		t.Fatal(err)
	}
	a, _, err := i.Selection([]string{path})
	if err != nil {
		t.Fatal(err)
	}
	if !a.Apple || a.RemovalProtected() {
		t.Fatal("owned live inspection did not admit downloaded Apple app")
	}
	if _, _, err := i.Selection([]string{data}); err == nil {
		t.Fatal("an identifier alone admitted Apple-related data removal")
	}
	for _, location := range i.Summary().Locations {
		if location.Path == data && (location.State != "kept" || location.Bytes != nil) {
			t.Fatal("Apple-related data acquired an eligible measurement")
		}
	}
	encoded, err := json.Marshal(a)
	if err != nil {
		t.Fatal(err)
	}
	var decoded App
	if err := json.Unmarshal(encoded, &decoded); err != nil {
		t.Fatal(err)
	}
	if !decoded.RemovalProtected() {
		t.Fatal("serialized legacy record minted live Apple removal eligibility")
	}
}

func TestPrivateAppInspectionMeasuresOnlyRelatedScopesAndKeepsUnknownSizes(t *testing.T) {
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	path := catalogueBundle(t, applications, "Notely.app", "com.example.Notely")
	data := filepath.Join(home, "Library/Preferences/com.example.Notely.plist")
	group := filepath.Join(home, "Library/Group Containers/group.com.example.Notely")
	put(t, data, 512)
	put(t, filepath.Join(group, "shared"), 512)
	put(t, filepath.Join(home, "Unrelated", "large"), 2<<20)
	c := relatedCatalogue(t, applications)
	i, err := InspectApplication(context.Background(), InspectionOptions{Home: home, Threads: 1}, relatedBundle(t, c, path), c, nil)
	if err != nil {
		t.Fatal(err)
	}
	report := i.Summary()
	if report.CatalogueRevision != c.Revision || report.Application.MetadataRevision == "" {
		t.Fatal("inspection did not retain its own catalogue and bundle observations")
	}
	if !report.Complete || len(report.Locations) != 3 {
		t.Fatalf("inspection: %+v", report)
	}
	for _, location := range report.Locations {
		if location.Path == group {
			if location.State != "kept" || location.Bytes != nil || location.Alloc != nil || !location.Shared {
				t.Fatalf("shared data acquired an invented measurement: %+v", location)
			}
		} else if location.State != "measured" || location.Bytes == nil || location.Alloc == nil {
			t.Fatalf("measured item: %+v", location)
		}
	}
	a, scopes, err := i.Selection([]string{path, data})
	if err != nil || a.Path != path || a.Bytes == 0 || len(a.Leftovers) != 1 || len(scopes) != 2 {
		t.Fatalf("selection: %+v %d %v", a, len(scopes), err)
	}
	for _, scope := range scopes {
		if _, ok := scope.Lookup(filepath.Join(home, "Unrelated")); ok {
			t.Fatal("unrelated subtree entered app context")
		}
	}
	if _, _, err := i.Selection([]string{group}); err == nil {
		t.Fatal("shared data became eligible")
	}
	if _, _, err := i.Selection([]string{filepath.Join(home, "Unrelated")}); err == nil {
		t.Fatal("unrelated path became eligible")
	}
	if _, _, err := i.Selection([]string{filepath.Join(filepath.Dir(data), "com.example.Notely.helper.plist")}); err == nil {
		t.Fatal("unmeasured matching prefix became permission")
	}
	if err := i.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	if i.RetainedBytes() < 4<<20 {
		t.Fatal("private scope capacity not charged")
	}
	if err := os.WriteFile(data, []byte("changed"), 0600); err != nil {
		t.Fatal(err)
	}
	if i.Revalidate(context.Background()) == nil {
		t.Fatal("candidate membership substituted for measured identity")
	}
}

func TestPrivateAppInspectionReportsAreIndependentAndJSONCannotMintScopes(t *testing.T) {
	home := t.TempDir()
	path := catalogueBundle(t, home, "Notely.app", "com.example.Notely")
	c := relatedCatalogue(t, home)
	i, err := InspectApplication(context.Background(), InspectionOptions{Home: home, Threads: 1}, relatedBundle(t, c, path), c, nil)
	if err != nil {
		t.Fatal(err)
	}
	report := i.Summary()
	original := *report.Locations[0].Bytes
	*report.Locations[0].Bytes = 999
	report.Locations[0].Path = "/modified"
	report.Application.Name = "modified"
	again := i.Summary()
	if *again.Locations[0].Bytes != original || again.Locations[0].Path != path || again.Application.Name == "modified" {
		t.Fatal("report modified private inspection")
	}
	encoded, err := json.Marshal(i)
	if err != nil {
		t.Fatal(err)
	}
	if string(encoded) != "{}" {
		t.Fatalf("private context exposed its fields: %s", encoded)
	}
	var decoded Inspection
	if err := json.Unmarshal(encoded, &decoded); err != nil {
		t.Fatal(err)
	}
	if decoded.Revalidate(context.Background()) == nil {
		t.Fatal("decoded value became a measurement")
	}
	if _, _, err := decoded.Selection([]string{path}); err == nil {
		t.Fatal("decoded value authorized selection")
	}
}

func TestPrivateAppInspectionKeepsDataFolderContainingTheChosenApplication(t *testing.T) {
	home := t.TempDir()
	container := filepath.Join(home, "Library/Application Support/Notely")
	path := catalogueBundle(t, container, "Notely.app", "com.example.Notely")
	put(t, filepath.Join(container, "settings"), 512)
	c := relatedCatalogue(t, container)
	i, err := InspectApplication(context.Background(), InspectionOptions{Home: home, Threads: 1}, relatedBundle(t, c, path), c, nil)
	if err != nil {
		t.Fatal(err)
	}
	report := i.Summary()
	if len(report.Locations) != 2 || report.Locations[1].Path != container || report.Locations[1].State != "kept" || report.Locations[1].Bytes != nil {
		t.Fatalf("enclosing app data: %+v", report)
	}
	if _, _, err := i.Selection([]string{container}); err == nil {
		t.Fatal("reset data could include the application bundle")
	}
	if _, _, err := i.Selection([]string{path}); err != nil {
		t.Fatal(err)
	}
}

func TestPrivateAppInspectionSupportsChosenAndHomeAliasesAndCancellation(t *testing.T) {
	realHome := t.TempDir()
	applications := filepath.Join(realHome, "Applications")
	path := catalogueBundle(t, applications, "Notely.app", "com.example.Notely")
	put(t, filepath.Join(realHome, "Library/Preferences/com.example.Notely.plist"), 512)
	alias := filepath.Join(t.TempDir(), "Home")
	if err := os.Symlink(realHome, alias); err != nil {
		t.Fatal(err)
	}
	c := relatedCatalogue(t, applications)
	chosen, err := ReadBundle(context.Background(), filepath.Join(alias, "Applications", filepath.Base(path)))
	if err != nil {
		t.Fatal(err)
	}
	i, err := InspectApplication(context.Background(), InspectionOptions{Home: alias, Threads: 1}, chosen, c, nil)
	if err != nil {
		t.Fatal(err)
	}
	data := filepath.Join(alias, "Library/Preferences/com.example.Notely.plist")
	if _, _, err := i.Selection([]string{chosen.Path, data}); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := InspectApplication(ctx, InspectionOptions{Home: alias}, chosen, c, nil); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancellation: %v", err)
	}
}
