package app

import (
	"path/filepath"
	"slices"
	"strings"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/volume"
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
		if location.Role == "application" && location.Path == report.Application.Path {
			context.Identifier = report.Application.BundleID
		}
		if location.Relation == "container-metadata" && location.ContainerMetadata != nil {
			context.Identifier = location.ContainerMetadata.Identifier
		}
		if location.Relation == "native-host" && location.NativeHost != nil {
			context.Browser = location.NativeHost.Browser
			context.Program = location.NativeHost.Program
		}
		if agent := location.LaunchAgent; agent != nil && (agent.Match == "verified" || agent.Match == "verified-earlier") &&
			agent.Scope == "" && agent.Label != "" && agent.TargetKind == "program" {
			context.ServiceLabel = agent.Label
			context.Program = agent.Target
		}
		item.AppContext = context
	}
}

func appReviewScope(plan *clean.Plan, report apps.InspectionSummary, links volume.Firmlinks) *clean.AppReviewScope {
	scope := &clean.AppReviewScope{Name: report.Application.Name, Path: report.Application.Path,
		BundleID: report.Application.BundleID, ApplicationMissing: report.ApplicationMissing, Complete: report.Complete}
	// Compare physical paths and conservatively treat case-only variants as
	// the same. A selected ancestor can carry its contents with it.
	key := func(path string) string { return strings.ToLower(filepath.Clean(links.Real(path))) }
	listed := make(map[string]bool, len(plan.Items))
	targets := make([]string, 0, len(plan.Items))
	for _, item := range plan.Items {
		path := key(item.Path)
		listed[path] = true
		if item.Blocked == "" && item.Action.Kind == "trash" {
			targets = append(targets, path)
		}
	}
	slices.Sort(targets)
	for _, installation := range report.OtherInstallations {
		path := key(installation.Path)
		if !listed[path] && !overlapsAppReviewTarget(path, targets) {
			scope.OtherInstallations = append(scope.OtherInstallations, installation)
		}
	}
	for _, location := range report.Locations {
		path := key(location.Path)
		if listed[path] || overlapsAppReviewTarget(path, targets) {
			continue
		}
		reason := location.Reason
		if reason == "" {
			reason = location.KeptBecause
		}
		disposition := "kept"
		if reason == "" {
			if location.State == "measured" && location.Bytes != nil && location.Alloc != nil && !location.Shared &&
				!location.Uncertain && location.OtherApplication == nil {
				reason, disposition = "Not selected for this review.", "unselected"
			} else {
				reason = "This location was not verified for removal."
			}
		}
		scope.Outside = append(scope.Outside, clean.AppReviewLocation{
			Path: location.Path, Reason: reason, Disposition: disposition,
			OtherApplication: location.OtherApplication, LaunchAgent: location.LaunchAgent,
		})
		listed[path] = true
	}
	return scope
}

func overlapsAppReviewTarget(path string, sorted []string) bool {
	if len(sorted) == 0 {
		return false
	}
	// A prefix ending at a directory boundary cannot match a sibling name.
	prefix := strings.TrimSuffix(path, "/") + "/"
	if first, _ := slices.BinarySearch(sorted, prefix); first < len(sorted) && strings.HasPrefix(sorted[first], prefix) {
		return true
	}
	// path was cleaned before this lookup. Reuse its prefixes for ancestors.
	for end := strings.LastIndexByte(path, '/'); end >= 0; end = strings.LastIndexByte(path[:end], '/') {
		if _, planned := slices.BinarySearch(sorted, path[:max(end, 1)]); planned {
			return true
		}
	}
	return false
}
