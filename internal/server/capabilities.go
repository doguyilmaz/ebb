package server

import (
	"runtime"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/state"
)

func engineCapabilities() []string {
	capabilities := []string{"selective-app-removal-v1", "verified-duplicate-removal-v1", "duplicate-copy-selection-v1", "duplicate-reference-search-v1", "shared-heavy-operations-v1", "engine-owner-v1", "review-lifecycle-v1", "cleanup-results-v1", "directory-list-v1", "large-file-kinds-v1", "operation-pages-v1", "reviewed-restore-v1"}
	if supportsScanPreview {
		capabilities = append(capabilities, "live-folders-v1")
	}
	if supportsHandoff {
		capabilities = append(capabilities, "idle-engine-handoff-v1", state.ServiceTransitionCapability)
	}
	capabilities = append(capabilities, "current-volume-capacity-v1", "cleanup-space-change-v1")
	capabilities = append(capabilities, "settings-compare-v1", "literal-protection-folders-v1", "protected-scan-settings-v1")
	capabilities = append(capabilities, "browse-review-scan-v1")
	if runtime.GOOS == "darwin" {
		capabilities = append(capabilities, "storage-location-catalog-v1")
		capabilities = append(capabilities, "bound-scan-root-v1", "bound-scan-update-v1")
		capabilities = append(capabilities, "independent-folder-duplicates-v1", "independent-folder-duplicate-removal-v1", "small-folder-reference-duplicates-v1", "image-candidate-catalog-v1", "pdf-candidate-catalog-v1")
		capabilities = append(capabilities, "verified-folder-reference-v1")
	}
	if apps.DirectInspectionSupported {
		capabilities = append(capabilities, "direct-app-inspection-v1", "app-observation-review-v1", "app-configuration-references-v1")
	}
	return capabilities
}
