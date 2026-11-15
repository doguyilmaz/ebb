package apps

import (
	"os"
	"strings"
)

// System protection follows location/flags, not the publisher identifier.
// Downloaded Apple apps can be reviewed through a fresh private inspection.
func systemProtectedBundle(path, resolved string, info os.FileInfo) bool {
	for _, candidate := range []string{path, resolved} {
		candidate = strings.ToLower(candidate)
		if rest, ok := strings.CutPrefix(candidate, "/system/volumes/data/"); ok {
			candidate = "/" + rest
		}
		for _, root := range []string{"/system", "/bin", "/sbin", "/usr", "/library/apple"} {
			if candidate == root || strings.HasPrefix(candidate, root+"/") {
				return true
			}
		}
	}
	return bundleRestricted(info)
}

// Old saved app records retain their conservative Apple policy. Only an owned
// live inspection can admit a downloaded Apple bundle to the common planner.
func (a App) RemovalProtected() bool { return a.Apple && !a.liveRemovalAllowed }
