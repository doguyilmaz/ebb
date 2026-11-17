package apps

import "strings"

// Only the per-application recent-document lists are candidates. Never match
// another app's sub-identifier, a global list, or the containing directory.
const recentDocumentsDirectory = "Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments"

func matchesRecentDocuments(name, identifier string) bool {
	for _, suffix := range []string{".sfl2", ".sfl3", ".sfl4"} {
		if strings.EqualFold(name, identifier+suffix) {
			return true
		}
	}
	return false
}
