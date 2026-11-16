package app

import (
	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/clean"
)

func attachAppReviewContext(plan *clean.Plan, report apps.InspectionSummary) {
	locations := make(map[string]apps.InspectedLocation, len(report.Locations))
	for _, location := range report.Locations {
		locations[location.Path] = location
	}
	for index := range plan.Items {
		item := &plan.Items[index]
		location, found := locations[item.Path]
		if !found {
			continue
		}
		context := &clean.AppReviewContext{Name: report.Application.Name, Role: location.Role, Relation: location.Relation}
		if location.Relation == "container-metadata" && location.ContainerMetadata != nil {
			context.Identifier = location.ContainerMetadata.Identifier
		}
		if location.Relation == "native-host" && location.NativeHost != nil {
			context.Browser = location.NativeHost.Browser
			context.Program = location.NativeHost.Program
		}
		item.AppContext = context
	}
}
