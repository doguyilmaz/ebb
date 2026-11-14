package server

import "github.com/doguyilmaz/ebb/internal/state"

func engineCapabilities() []string {
	return []string{"selective-app-removal-v1", "verified-duplicate-removal-v1", "shared-heavy-operations-v1", "idle-engine-handoff-v1", "engine-owner-v1", "review-lifecycle-v1", "cleanup-results-v1", "directory-list-v1", "operation-pages-v1", state.ServiceTransitionCapability}
}
