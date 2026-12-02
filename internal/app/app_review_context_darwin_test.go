package app

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/clean"
)

func TestAppRemovalReviewDistinguishesInstallationsWithoutRelatedFiles(t *testing.T) {
	a, application, preferences := inspectionApp(t)
	if err := os.Remove(preferences); err != nil {
		t.Fatal(err)
	}
	info, err := os.ReadFile(filepath.Join(application, "Contents", "Info.plist"))
	if err != nil {
		t.Fatal(err)
	}
	copyPath := filepath.Join(filepath.Dir(application), "Archives", "Notely.app")
	neighborPath := filepath.Join(filepath.Dir(application), "Workspace", "Notely.app")
	fixtures := map[string][]byte{
		copyPath:     info,
		neighborPath: []byte(strings.ReplaceAll(string(info), "com.example.Notely", "com.example.Other")),
	}
	for path, contents := range fixtures {
		dir := filepath.Join(path, "Contents")
		if err := os.MkdirAll(dir, 0700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(dir, "Info.plist"), contents, 0600); err != nil {
			t.Fatal(err)
		}
	}
	catalogue, err := a.AppCatalogue(context.Background(), nil)
	if err != nil || !slices.ContainsFunc(catalogue.Bundles, func(bundle apps.Bundle) bool {
		return bundle.Path == neighborPath && bundle.Name == "Notely" && bundle.BundleID == "com.example.Other"
	}) {
		t.Fatalf("same-name fixture was not in the catalogue: %v", err)
	}
	id := strings.Repeat("e", 32)
	report := readyInspection(t, a, application, id).Report
	if len(report.Locations) != 1 || len(report.OtherInstallations) != 1 ||
		report.OtherInstallations[0].Path != copyPath || report.OtherInstallations[0].BundleID != "com.example.Notely" {
		t.Fatalf("wrong independently recorded installations: %+v; locations: %+v", report.OtherInstallations, report.Locations)
	}
	paths := []string{application}
	plan, err := a.Plan(clean.Request{App: application, AppInspection: id, AppPaths: &paths, Source: "native-apps"})
	if err != nil {
		t.Fatal(err)
	}
	if plan.AppReview == nil || len(plan.AppReview.Outside) != 0 || !slices.Equal(plan.AppReview.OtherInstallations, report.OtherInstallations) ||
		len(plan.Items) != 1 || plan.Items[0].Path != application {
		t.Fatalf("review presented the wrong installations or targets: %+v", plan)
	}
	for _, path := range []string{copyPath, neighborPath} {
		requested := []string{path}
		if _, err := a.Plan(clean.Request{App: application, AppInspection: id, AppPaths: &requested, Source: "native-apps"}); err == nil {
			t.Fatalf("unselected installation unexpectedly became a review target: %s", path)
		}
	}
}

func TestAppReviewContextPreservesExactAssociationsWithoutGrantingAuthority(t *testing.T) {
	a, application, preferences := inspectionApp(t)
	program := filepath.Join(application, "Contents/MacOS/Host")
	write(t, program, 64)
	container := filepath.Join(a.Env.Home(), "Library/Containers/01234567-89AB-CDEF-0123-456789ABCDEF")
	document := filepath.Join(container, "Data/Documents/owned.txt")
	write(t, document, 256)
	metadata := filepath.Join(container, ".com.apple.containermanagerd.metadata.plist")
	metadataBytes := []byte(`<plist version="1.0"><dict><key>MCMMetadataIdentifier</key><string>com.example.Notely</string></dict></plist>`)
	if err := os.WriteFile(metadata, metadataBytes, 0600); err != nil {
		t.Fatal(err)
	}
	registration := filepath.Join(a.Env.Home(), "Library/Application Support/Google/Chrome/NativeMessagingHosts/connection.json")
	write(t, registration, 0)
	manifest, _ := json.Marshal(map[string]any{"name": "fixture.connection", "type": "stdio", "path": program, "unrelatedPrivateField": "must-not-be-carried-into-review"})
	if err := os.WriteFile(registration, manifest, 0600); err != nil {
		t.Fatal(err)
	}
	id := strings.Repeat("7", 32)
	readyInspection(t, a, application, id)
	paths := []string{container, registration}
	plan, err := a.Plan(clean.Request{App: application, AppInspection: id, AppPaths: &paths, Source: "native-app-reset"})
	if err != nil {
		t.Fatal(err)
	}
	if len(plan.Items) != 2 {
		t.Fatalf("unexpected review targets: %+v", plan.Items)
	}
	if plan.AppReview == nil || plan.AppReview.Path != application || plan.AppReview.ApplicationMissing {
		t.Fatalf("missing installed-app scope: %+v", plan.AppReview)
	}
	outside := map[string]clean.AppReviewLocation{}
	for _, location := range plan.AppReview.Outside {
		outside[location.Path] = location
	}
	if outside[application].Disposition != "unselected" || outside[preferences].Disposition != "unselected" || outside[container].Path != "" || outside[registration].Path != "" {
		t.Fatalf("unexpected locations outside selection: %v", outside)
	}
	for _, item := range plan.Items {
		context := item.AppContext
		if context == nil || context.Name != "Notely" || context.Role != "data" {
			t.Fatalf("missing app context: %+v", item)
		}
		switch item.Path {
		case container:
			if context.Relation != "container-metadata" || context.Identifier != "com.example.Notely" || context.Program != "" {
				t.Fatalf("container context: %+v", context)
			}
		case registration:
			if context.Relation != "native-host" || context.Browser != "Google Chrome" || context.Program != program || context.Identifier != "" {
				t.Fatalf("browser context: %+v", context)
			}
		default:
			t.Fatalf("unselected target entered review: %s", item.Path)
		}
	}
	saved, err := a.GetPlan(plan.ID)
	if err != nil {
		t.Fatal(err)
	}
	encoded, err := json.Marshal(saved)
	if err != nil || !strings.Contains(string(encoded), `"appContext"`) || !strings.Contains(string(encoded), `"appReview"`) || strings.Contains(string(encoded), "must-not-be-carried-into-review") {
		t.Fatalf("review serialization: %s %v", encoded, err)
	}
	// Presentation fields cannot replace the private identity proof, even if a
	// caller changes them to agree with newly substituted container metadata.
	for index := range plan.Items {
		plan.Items[index].AppContext.Identifier = "com.example.Other"
		plan.Items[index].AppContext.Program = preferences
	}
	plan.AppReview.Outside = append(plan.AppReview.Outside, clean.AppReviewLocation{Path: container, Reason: "untrusted display metadata"})
	changed := strings.ReplaceAll(string(metadataBytes), "com.example.Notely", "com.example.Other")
	if err := os.WriteFile(metadata, []byte(changed), 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(plan.ID); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Execute(context.Background(), plan.ID, nil); !errors.Is(err, ErrAppInspectionChanged) {
		t.Fatalf("changed observation was not refused: %v", err)
	}
	for _, review := range a.Reviews() {
		if review.Plan.ID == plan.ID {
			t.Error("the refused application review stayed in the saved list")
		}
	}
	if _, err := a.Review(plan.ID); !errors.Is(err, ErrAppInspectionChanged) {
		t.Errorf("saved review reopened after its proof changed: %v", err)
	}
	if _, err := a.GetPlan(plan.ID); !errors.Is(err, ErrAppInspectionChanged) {
		t.Errorf("legacy lookup reopened the changed review: %v", err)
	}
	if _, err := a.Approve(plan.ID); !errors.Is(err, ErrAppInspectionChanged) {
		t.Errorf("review accepted another approval after its proof changed: %v", err)
	}
	if err := os.WriteFile(metadata, metadataBytes, 0600); err != nil {
		t.Fatal(err)
	}
	if result, err := a.Execute(context.Background(), plan.ID, nil); !errors.Is(err, ErrAppInspectionChanged) || len(result.Ops) != 0 {
		t.Errorf("retired review accepted another execution: %+v %v", result, err)
	}
	if err := a.DiscardPlan(plan.ID); err != nil {
		t.Errorf("open sheet could not discard the retired review: %v", err)
	}
	for _, path := range []string{application, preferences, registration, document, program} {
		if _, err := os.Lstat(path); err != nil {
			t.Fatalf("refused review changed %s: %v", path, err)
		}
	}
}

func TestSavedAppReviewReflectsCurrentProtection(t *testing.T) {
	a, bundle, preferences := inspectionApp(t)
	ctx := context.Background()
	cache := filepath.Join(a.Env.Home(), "Library/Caches/com.example.Notely")
	write(t, filepath.Join(cache, "entry"), 256)
	if _, err := a.Scan(ctx, ScanOptions{Root: a.Env.Home(), Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	check := func(bundleProtection, cacheProtection string) {
		t.Helper()
		catalogue, err := a.Apps(ctx)
		if err != nil || len(catalogue.Apps) != 1 {
			t.Fatalf("saved catalogue: %+v, %v", catalogue, err)
		}
		app := catalogue.Apps[0]
		reasons := make(map[string]string)
		for _, target := range app.Leftovers {
			reasons[target.Path] = target.Protection
		}
		cacheReason, hasCache := reasons[cache]
		prefReason, hasPreferences := reasons[preferences]
		if app.Path != bundle || app.Protection != bundleProtection || !hasCache || cacheReason != cacheProtection || !hasPreferences || prefReason != "" {
			t.Fatalf("unexpected protection: bundle %q, locations %+v", app.Protection, reasons)
		}
	}
	check("", "")
	before := a.Settings()
	changed := before
	changed.Protect = []string{cache, filepath.Join(bundle, "Contents/Info.plist")}
	if _, err := a.SaveSettingsIfCurrent(before, changed); err != nil {
		t.Fatal(err)
	}
	check("contains-rule", "rule")
	paths := []string{cache, preferences}
	plan, err := a.Plan(clean.Request{App: bundle, AppPaths: &paths, Source: "native-app-reset"})
	if err != nil {
		t.Fatal(err)
	}
	if len(plan.Items) != 2 {
		t.Fatalf("unexpected review: %+v", plan.Items)
	}
	for _, item := range plan.Items {
		if item.Path == cache && item.Blocked == "" || item.Path == preferences && item.Blocked != "" || !slices.Contains(paths, item.Path) {
			t.Fatalf("review disagrees with saved catalogue: %+v", item)
		}
	}
	if _, err := a.SaveSettingsIfCurrent(changed, before); err != nil {
		t.Fatal(err)
	}
	check("", "")
}
