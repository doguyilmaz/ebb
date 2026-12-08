package sys

import "testing"

func TestAppBundlePathRequiresAnExecutableCodeLocation(t *testing.T) {
	for _, path := range []string{
		"/Applications/ebb.app/Contents/MacOS/ebb",
		"/Applications/ebb.app/Contents/Helpers/ebb",
	} {
		if got := AppBundlePath(path); got != "/Applications/ebb.app" {
			t.Errorf("bundle root for %q: %q", path, got)
		}
	}
	for _, path := range []string{
		"ebb.app/Contents/Helpers/ebb", "/Applications/ebb/Contents/Helpers/ebb",
		"/Applications/ebb.app/Other/Helpers/ebb", "/Applications/ebb.app/Contents/Resources/ebb",
		"/Applications/ebb.app/Contents/Helpers/data/ebb", "/Applications/ebb.app/Contents/Helpers/../Resources/ebb",
	} {
		if got := AppBundlePath(path); got != "" {
			t.Errorf("not a conventional code location %q: %q", path, got)
		}
	}
}
