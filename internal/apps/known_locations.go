package apps

import (
	"os"
	"path/filepath"
	"slices"
	"strings"

	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/tree"
)

// Defaults documented by the producers; see docs/qa/native-known-app-data.md.
// A display name is not enough to opt an app into another product's defaults.
func knownLocations(bundleID string) []knownLocation {
	switch strings.ToLower(bundleID) {
	case "com.google.chrome":
		return []knownLocation{{path: "Library/Application Support/Google/Chrome"}, {path: "Library/Caches/Google/Chrome"}}
	case "com.microsoft.vscode":
		return []knownLocation{{path: "Library/Application Support/Code"}, {path: ".vscode", contents: true}, {path: ".vscode-shared", shared: true}}
	default:
		return nil
	}
}

func (s Source) addKnownLocations(a *App) {
	if s.Env.OS() != "darwin" {
		return
	}
	for _, location := range knownLocations(a.BundleID) {
		path := filepath.Join(s.Env.Home(), location.path)
		id, ok := s.Tree.Lookup(s.Links.Real(path))
		if !ok || s.Tree.Node(id).Kind != tree.KindDir || s.Tree.FlagAbove(id, tree.FlagDenied|tree.FlagMount) {
			continue
		}
		paths := []string{path}
		if location.contents {
			paths = nil
			entries, _ := os.ReadDir(path)
			for _, entry := range entries {
				if entry.IsDir() || entry.Type().IsRegular() {
					paths = append(paths, filepath.Join(path, entry.Name()))
				}
			}
		}
		for _, candidate := range paths {
			if child, seen := s.Tree.Lookup(s.Links.Real(candidate)); seen && s.Tree.FlagAbove(child, tree.FlagDenied|tree.FlagMount) {
				continue
			}
			target, ok := s.target(candidate)
			if !ok {
				continue
			}
			if !slices.ContainsFunc(a.Leftovers, func(t finding.Target) bool { return t.Path == target.Path }) {
				a.Leftovers = append(a.Leftovers, target)
			}
			if location.shared {
				a.SharedPaths = append(a.SharedPaths, target.Path)
			}
		}
	}
}
