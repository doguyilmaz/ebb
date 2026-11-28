package clean

import "github.com/doguyilmaz/ebb/internal/apps"

// AppReviewScope describes an inspection at review time. Only Items supplies
// execution targets, and those targets are independently revalidated.
type AppReviewScope struct {
	Name               string                         `json:"name"`
	Path               string                         `json:"path"`
	BundleID           string                         `json:"bundleId,omitempty"`
	ApplicationMissing bool                           `json:"applicationMissing"`
	Complete           bool                           `json:"complete"`
	Outside            []AppReviewLocation            `json:"outside,omitempty"`
	OtherInstallations []apps.RelatedApplicationMatch `json:"otherInstallations,omitempty"`
}

type AppReviewLocation struct {
	Path             string                        `json:"path"`
	Reason           string                        `json:"reason"`
	Disposition      string                        `json:"disposition,omitempty"` // unselected | kept
	OtherApplication *apps.RelatedApplicationMatch `json:"otherApplication,omitempty"`
	LaunchAgent      *apps.LaunchAgentReference    `json:"launchAgent,omitempty"`
}
