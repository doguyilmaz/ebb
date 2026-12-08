package apps

import (
	"path/filepath"
	"strings"

	"github.com/doguyilmaz/ebb/internal/tree"
)

// scannedBundles only uses the published tree. Standard app locations and
// the selected scan folder each include one vendor-folder level; application
// internals are never traversed to present embedded helpers as separate apps.
func (s Source) scannedBundles() []string {
	roots := []string{"/Applications", filepath.Join(s.Env.Home(), "Applications"), "/System/Applications",
		filepath.Join(s.Env.Home(), "Desktop"), filepath.Join(s.Env.Home(), "Downloads"), s.Tree.RootPath()}
	seenDirs := map[tree.ID]bool{}
	seenApps := map[tree.ID]bool{}
	var bundles []string
	add := func(id tree.ID) {
		if !seenApps[id] {
			seenApps[id] = true
			bundles = append(bundles, s.Tree.Path(id))
		}
	}
	isApp := func(name string) bool { return strings.EqualFold(filepath.Ext(name), ".app") }
	for _, root := range roots {
		id, ok := s.Tree.Lookup(s.Links.Real(root))
		if !ok || seenDirs[id] {
			continue
		}
		seenDirs[id] = true
		if isApp(root) {
			add(id)
			continue
		}
		for _, child := range s.Tree.Children(id) {
			n := s.Tree.Node(child)
			if n.Kind != tree.KindDir {
				continue
			}
			if isApp(n.Name) {
				add(child)
				continue
			}
			if seenDirs[child] {
				continue
			}
			seenDirs[child] = true
			for _, nested := range s.Tree.Children(child) {
				if n := s.Tree.Node(nested); n.Kind == tree.KindDir && isApp(n.Name) {
					add(nested)
				}
			}
		}
	}
	return bundles
}
