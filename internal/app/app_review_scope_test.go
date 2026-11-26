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
