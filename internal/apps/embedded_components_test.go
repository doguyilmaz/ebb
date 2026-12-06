package apps

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
)

func TestInspectionReportsEmbeddedComponentsWithoutExpandingItsSelection(t *testing.T) {
	ctx := context.Background()
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	app := catalogueBundle(t, applications, "Studio.app", "org.example.Studio")
	login := catalogueBundle(t, filepath.Join(app, "Contents/Library/LoginItems"), "Studio Helper.app", "org.example.Companion")
	nested := catalogueBundle(t, filepath.Join(login, "Contents/PlugIns"), "HelperShare.appex", "org.example.HelperShare")
	xpc := catalogueBundle(t, filepath.Join(app, "Contents/XPCServices"), "Render.xpc", "org.example.Render")
	plugin := catalogueBundle(t, filepath.Join(app, "Contents/PlugIns"), "Share.appex", "org.example.Share")
	catalogueBundle(t, filepath.Join(app, "Contents/Resources"), "Example.app", "org.example.Example")
	external := filepath.Join(home, "Library/Caches/org.example.Companion")
	put(t, filepath.Join(external, "kept.dat"), 128)
	catalogue := relatedCatalogue(t, applications)
	if len(catalogue.Bundles) != 1 {
		t.Fatalf("embedded bundles entered the app library: %+v", catalogue.Bundles)
	}
	inspection, err := InspectApplication(ctx, InspectionOptions{Home: home, Threads: 1}, relatedBundle(t, catalogue, app), catalogue, nil)
	if err != nil {
		t.Fatal(err)
	}
	report := inspection.Summary().Components
	if report == nil || !report.Complete || len(report.Items) != 4 {
		t.Fatalf("embedded declarations: %+v", report)
	}
	expected := map[string]string{login: "login-item", xpc: "xpc-service", plugin: "extension", nested: "extension"}
	parents := map[string]string{nested: login}
	for _, item := range report.Items {
		if expected[item.Path] != item.Kind || item.Name != "Café 東京" || item.BundleID == "" || item.ParentPath != parents[item.Path] {
			t.Fatalf("incorrect declaration: %+v", item)
		}
	}
	for _, path := range []string{login, xpc, plugin, nested, external} {
		if _, _, err := inspection.Selection([]string{path}); err == nil {
			t.Fatalf("component evidence acquired removal authority: %s", path)
		}
	}
	report.Items[0].Name = "Changed copy"
	if inspection.Summary().Components.Items[0].Name != "Café 東京" {
		t.Fatal("returned declaration mutated the inspection")
	}
}

func TestEmbeddedComponentsReportNestedDepthLimitAndRetainParents(t *testing.T) {
	ctx := context.Background()
	app := catalogueBundle(t, t.TempDir(), "Studio.app", "org.example.Studio")
	parent := app
	for depth := 1; depth <= embeddedDepthLimit+1; depth++ {
		parent = catalogueBundle(t, filepath.Join(parent, "Contents/XPCServices"), "Render.xpc", fmt.Sprintf("org.example.Render%d", depth))
	}
	bundle, err := ReadBundle(ctx, app)
	if err != nil {
		t.Fatal(err)
	}
	report := observeEmbeddedComponents(ctx, bundle)
	if report == nil || report.Complete || len(report.Items) != embeddedDepthLimit ||
		len(report.Issues) != 1 || report.Issues[0].Path != filepath.Dir(parent) {
		t.Fatalf("component depth evidence: %+v", report)
	}
	for index := 1; index < len(report.Items); index++ {
		if report.Items[index].ParentPath != report.Items[index-1].Path {
			t.Fatalf("nested component has the wrong parent: %+v", report.Items[index])
		}
	}
}

func TestEmbeddedComponentMetadataChecksDeviceBeforeReading(t *testing.T) {
	ctx := context.Background()
	app := catalogueBundle(t, t.TempDir(), "Studio.app", "org.example.Studio")
	bundle, err := ReadBundle(ctx, app)
	if err != nil {
		t.Fatal(err)
	}
	device := bundle.stamp.directory.device + 1
	budget := int64(4096)
	path := filepath.Join(bundle.stamp.resolved, "Contents", "Info.plist")
	if _, _, err := readRelatedMetadataOnDevice(ctx, path, &budget, &device); err == nil || budget != 4096 {
		t.Fatalf("a different-volume metadata read acquired bytes: %v, remaining %d", err, budget)
	}
}

func TestEmbeddedComponentCheckKeepsLocalResultsWhenAnotherEntryIsUnavailable(t *testing.T) {
	ctx := context.Background()
	home := t.TempDir()
	app := catalogueBundle(t, home, "Studio.app", "org.example.Studio")
	scope := filepath.Join(app, "Contents/XPCServices")
	local := catalogueBundle(t, scope, "Local.xpc", "org.example.Local")
	outside := catalogueBundle(t, home, "Outside.xpc", "org.example.Outside")
	link := filepath.Join(scope, "Linked.xpc")
	if err := os.Symlink(outside, link); err != nil {
		t.Fatal(err)
	}
	bundle, err := ReadBundle(ctx, app)
	if err != nil {
		t.Fatal(err)
	}
	report := observeEmbeddedComponents(ctx, bundle)
	if report == nil || report.Complete || len(report.Items) != 1 || report.Items[0].Path != local ||
		len(report.Issues) != 1 || report.Issues[0].Path != link {
		t.Fatalf("mixed local and linked declarations: %+v", report)
	}
}

func TestEmbeddedComponentCheckReportsItsEntryLimit(t *testing.T) {
	ctx := context.Background()
	app := catalogueBundle(t, t.TempDir(), "Studio.app", "org.example.Studio")
	scope := filepath.Join(app, "Contents/PlugIns")
	if err := os.MkdirAll(scope, 0700); err != nil {
		t.Fatal(err)
	}
	for index := 0; index <= embeddedDirectoryLimit; index++ {
		if err := os.Mkdir(filepath.Join(scope, fmt.Sprintf("Resource%d", index)), 0700); err != nil {
			t.Fatal(err)
		}
	}
	bundle, err := ReadBundle(ctx, app)
	if err != nil {
		t.Fatal(err)
	}
	report := observeEmbeddedComponents(ctx, bundle)
	if report == nil || report.Complete || len(report.Items) != 0 || len(report.Issues) != 1 || report.Issues[0].Path != scope {
		t.Fatalf("entry-limit evidence: %+v", report)
	}
}

func TestEmbeddedComponentCheckDistinguishesLinkedLibraryFromAnAbsentScope(t *testing.T) {
	ctx := context.Background()
	app := catalogueBundle(t, t.TempDir(), "Studio.app", "org.example.Studio")
	library := filepath.Join(app, "Contents/Library")
	if err := os.Symlink(t.TempDir(), library); err != nil {
		t.Fatal(err)
	}
	bundle, err := ReadBundle(ctx, app)
	if err != nil {
		t.Fatal(err)
	}
	report := observeEmbeddedComponents(ctx, bundle)
	if report == nil || report.Complete || len(report.Items) != 0 || len(report.Issues) != 1 || report.Issues[0].Path != library {
		t.Fatalf("linked Library reported as an absent login-item scope: %+v", report)
	}
}
