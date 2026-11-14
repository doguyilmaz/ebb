package sys

import (
	"path/filepath"
	"strings"
)

// AppBundlePath identifies the conventional location of a main executable or
// a directly bundled helper. This is layout information, not code-signing or
// permission verification.
func AppBundlePath(exe string) string {
	if !filepath.IsAbs(exe) {
		return ""
	}
	dir := filepath.Dir(filepath.Clean(exe))
	if name := filepath.Base(dir); name != "MacOS" && name != "Helpers" {
		return ""
	}
	contents := filepath.Dir(dir)
	if filepath.Base(contents) != "Contents" {
		return ""
	}
	bundle := filepath.Dir(contents)
	if !strings.EqualFold(filepath.Ext(bundle), ".app") {
		return ""
	}
	return bundle
}
