package app

import (
	"path/filepath"
	"runtime"
	"strings"
)

// scannedPath addresses a saved tree in its original spelling. macOS can
// present a path using the Data volume or a short system alias even though
// the saved scan used another spelling. Work from the recorded root and
// fixed aliases without resolving links or touching the live filesystem.
func (a *App) scannedPath(root, path string) (string, error) {
	if strings.ContainsRune(path, 0) || !filepath.IsAbs(path) {
		return "", ErrOutsideRoot
	}
	real := a.Links.Real(filepath.Clean(path))
	if within(real, root) {
		return real, nil
	}
	if runtime.GOOS == "darwin" {
		recorded := macOSPrivatePath(a.Links.Display(root))
		requested := macOSPrivatePath(a.Links.Display(real))
		if requested == recorded {
			return root, nil
		}
		if suffix, ok := strings.CutPrefix(requested, strings.TrimSuffix(recorded, "/")+"/"); ok {
			return filepath.Join(root, suffix), nil
		}
	}
	return "", ErrOutsideRoot
}

func macOSPrivatePath(path string) string {
	component, _, _ := strings.Cut(strings.TrimPrefix(path, "/"), "/")
	switch component {
	case "etc", "tmp", "var":
		return "/private" + path
	default:
		return path
	}
}
