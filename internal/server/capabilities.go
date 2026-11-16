package server

import (
	"runtime"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/state"
)

func engineCapabilities() []string {
	capabilities := []string{"selective-app-removal-v1", "verified-duplicate-removal-v1", "duplicate-reference-search-v1", "shared-heavy-operations-v1", "idle-engine-handoff-v1", "engine-owner-v1", "review-lifecycle-v1", "cleanup-results-v1", "directory-list-v1", "operation-pages-v1", state.ServiceTransitionCapability}
	capabilities = append(capabilities, "current-volume-capacity-v1")
	if runtime.GOOS == "darwin" {
		// Search/report capability only; private removal needs its own owner.
		capabilities = append(capabilities, "independent-folder-duplicates-v1")
	}
	if apps.DirectInspectionSupported {
		capabilities = append(capabilities, "direct-app-inspection-v1", "app-observation-review-v1")
	}
	return capabilities
}
