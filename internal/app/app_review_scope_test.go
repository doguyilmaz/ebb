package app

import (
	"reflect"
	"testing"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/volume"
)

func TestAppReviewScopeOmitsLocationsCoveredByPlannedActions(t *testing.T) {
	plan := &clean.Plan{Items: []clean.Item{
		{Path: "/private/Studio/Data", Action: finding.Action{Kind: "trash"}},
		{Path: "/private/Studio/Preferences", Action: finding.Action{Kind: "trash"}, Blocked: "Protected"},
	}}
	var locations []apps.InspectedLocation
	for _, path := range []string{"/private/Studio", "/private/Studio/Data", "/private/Studio/data/Cache", "/private/Studio/Data Backup", "/private/Studio/Preferences", "/private/Studio/Preferences/Other"} {
		locations = append(locations, apps.InspectedLocation{RelatedLocation: apps.RelatedLocation{Path: path}})
	}
	locations[5].Reason = "Shared with another app."
	scope := appReviewScope(plan, apps.InspectionSummary{Locations: locations}, volume.Firmlinks{})
	want := []clean.AppReviewLocation{
		{Path: "/private/Studio/Data Backup", Reason: "Not selected for this review."},
		{Path: "/private/Studio/Preferences/Other", Reason: "Shared with another app."},
	}
	if !reflect.DeepEqual(scope.Outside, want) {
		t.Fatalf("outside = %+v; want %+v", scope.Outside, want)
	}
}
