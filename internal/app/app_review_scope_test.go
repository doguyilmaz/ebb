package app

import (
	"fmt"
	"reflect"
	"slices"
	"testing"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/volume"
)

func BenchmarkAppReviewScope(b *testing.B) {
	for _, size := range []struct {
		name               string
		locations, targets int
	}{
		{"Typical", 32, 4},
		{"CatalogueLimit", 513, 256},
	} {
		b.Run(size.name, func(b *testing.B) {
			plan := &clean.Plan{}
			report := apps.InspectionSummary{}
			bytes := uint64(4096)
			for n := range size.locations {
				path := fmt.Sprintf("/Users/studio/Library/Application Support/Harbor/Workspace %03d", n)
				report.Locations = append(report.Locations, apps.InspectedLocation{
					RelatedLocation: apps.RelatedLocation{Path: path}, State: "measured", Bytes: &bytes, Alloc: &bytes,
				})
				if n < size.targets {
					plan.Items = append(plan.Items, clean.Item{Path: path, Action: finding.Action{Kind: "trash"}})
				}
			}
			b.ReportAllocs()
			for b.Loop() {
				scope := appReviewScope(plan, report, volume.Firmlinks{})
				if len(scope.Outside) != size.locations-size.targets {
					b.Fatalf("wrong number of outside locations: %d", len(scope.Outside))
				}
			}
		})
	}
}

func TestAppReviewScopeOmitsLocationsCoveredByPlannedActions(t *testing.T) {
	plan := &clean.Plan{Items: []clean.Item{
		{Path: "/private/Studio/Data", Action: finding.Action{Kind: "trash"}},
		{Path: "/private/Studio/Preferences", Action: finding.Action{Kind: "trash"}, Blocked: "Protected"},
	}}
	var locations []apps.InspectedLocation
	for _, path := range []string{"/private/Studio", "/private/Studio/Data", "/private/Studio/data/Cache", "/private/Studio/Data Backup", "/private/Studio/Preferences", "/private/Studio/Preferences/Other", "/private/Studio/Unchecked"} {
		locations = append(locations, apps.InspectedLocation{RelatedLocation: apps.RelatedLocation{Path: path}})
	}
	bytes := uint64(256)
	locations[3].State, locations[3].Bytes, locations[3].Alloc = "measured", &bytes, &bytes
	locations[5].Reason = "Shared with another app."
	locations[6].State = "unavailable"
	scope := appReviewScope(plan, apps.InspectionSummary{Locations: locations}, volume.Firmlinks{})
	want := []clean.AppReviewLocation{
		{Path: "/private/Studio/Data Backup", Reason: "Not selected for this review.", Disposition: "unselected"},
		{Path: "/private/Studio/Preferences/Other", Reason: "Shared with another app.", Disposition: "kept"},
		{Path: "/private/Studio/Unchecked", Reason: "This location was not verified for removal.", Disposition: "kept"},
	}
	if !reflect.DeepEqual(scope.Outside, want) {
		t.Fatalf("outside = %+v; want %+v", scope.Outside, want)
	}
}

func TestAppReviewScopeDoesNotPromiseToKeepAnInstallationInAPlannedFolder(t *testing.T) {
	const installation = "/Volumes/Studio/Backups/Apps/Harbor.app"
	const sibling = "/Volumes/Studio/Backups/Apps Archive/Harbor.app"
	plan := &clean.Plan{Items: []clean.Item{{
		Path: "/Volumes/Studio/Backups/Apps", Action: finding.Action{Kind: "trash"},
	}}}
	report := apps.InspectionSummary{OtherInstallations: []apps.RelatedApplicationMatch{{Path: installation}, {Path: sibling}}}
	scope := appReviewScope(plan, report, volume.Firmlinks{})
	if len(scope.OtherInstallations) != 1 || scope.OtherInstallations[0].Path != sibling {
		t.Fatalf("outside installations = %+v", scope.OtherInstallations)
	}
}

func TestAppReviewScopeKeepsRecordedEvidenceInExclusions(t *testing.T) {
	match := &apps.RelatedApplicationMatch{Name: "Harbor Studio", Path: "/Applications/Harbor Archive.app",
		BundleID: "org.example.harbor", Kind: "same-identifier"}
	agent := &apps.LaunchAgentReference{Label: "org.example.harbor.shared", Scope: "system", Match: "earlier-path",
		Target: "/Applications/Harbor Earlier.app/Contents/MacOS/Worker", ConflictPath: "/Library/LaunchAgents/Other.plist"}
	const preferences = "/Users/studio/Library/Preferences/org.example.harbor.plist"
	const service = "/Library/LaunchDaemons/Harbor.plist"
	bytes := uint64(4096)
	report := apps.InspectionSummary{Application: apps.Bundle{Path: "/Applications/Harbor Studio.app", BundleID: "org.example.harbor"}, Locations: []apps.InspectedLocation{
		{State: "measured", Bytes: &bytes, Alloc: &bytes, RelatedLocation: apps.RelatedLocation{Path: preferences, OtherApplication: match}},
		{State: "kept", RelatedLocation: apps.RelatedLocation{Path: service, KeptBecause: "System service stays kept.", LaunchAgent: agent}},
	}}
	plan := &clean.Plan{Items: []clean.Item{{Path: "/Applications/Harbor Studio.app", Action: finding.Action{Kind: "trash"}}}}
	scope := appReviewScope(plan, report, volume.Firmlinks{})
	want := []clean.AppReviewLocation{
		{Path: preferences, Reason: "This location was not verified for removal.", Disposition: "kept", OtherApplication: match},
		{Path: service, Reason: "System service stays kept.", Disposition: "kept", LaunchAgent: agent},
	}
	if !reflect.DeepEqual(scope.Outside, want) {
		t.Fatalf("recorded exclusions = %+v; want %+v", scope.Outside, want)
	}
	if len(plan.Items) != 1 || plan.Items[0].Path != "/Applications/Harbor Studio.app" {
		t.Fatalf("the outside evidence altered the proposed items: %+v", plan.Items)
	}
	plan.Items = []clean.Item{{Path: "/Users/studio/Library/Caches/org.example.harbor", Action: finding.Action{Kind: "trash"}}}
	if scope := appReviewScope(plan, report, volume.Firmlinks{}); scope.BundleID != "org.example.harbor" || scope.Path != report.Application.Path {
		t.Fatalf("the data-only review lost the application identity: %+v", scope)
	}
}

func TestAppReviewOverlapPreservesDirectoryBoundaries(t *testing.T) {
	paths := []string{"/", "/app", "/app-data", "/app/data", "/app/data/private", "/app/datastore", "/application/data",
		"/app/data-archive", "/app/data/archive", "/app/data/archive-old", "/private/studio/a b/日本語"}
	for _, targets := range [][]string{nil, {"/"}, {"/app/data"}, {"/app/data-archive", "/app/data/archive"}, {"/app-data", "/private/studio/a b/日本語"}} {
		slices.Sort(targets)
		for _, path := range paths {
			want := slices.ContainsFunc(targets, func(target string) bool {
				return target != path && (within(path, target) || within(target, path))
			})
			if slices.Contains(targets, path) {
				continue // The caller excludes the exact target before checking overlap.
			}
			if got := overlapsAppReviewTarget(path, targets); got != want {
				t.Errorf("targets %q path %q overlap = %v; want %v", targets, path, got, want)
			}
		}
	}
}
