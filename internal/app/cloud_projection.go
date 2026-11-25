package app

import (
	"path/filepath"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/tree"
)

func projectCloudProtection(item api.Item, locations clean.CloudLocations, t *tree.Tree, id tree.ID) api.Item {
	item.CloudProtected = locations.Contains(item.Path) || t.FlagAbove(id, tree.FlagSyncRoot)
	return item
}

// Only concrete chart entries get an eligibility hint. A merged chart bucket
// may hold paths from different scopes and already opens the actual file list.
func projectCloudSlice(node *tree.SliceNode, path string, locations clean.CloudLocations, t *tree.Tree, inherited bool) {
	node.CloudProtected = inherited || locations.Contains(path) || t.Node(node.ID).Flags&tree.FlagSyncRoot != 0
	for _, child := range node.Children {
		if child.ID != tree.None && child.Kind != tree.KindSmall {
			projectCloudSlice(child, filepath.Join(path, child.Name), locations, t, node.CloudProtected)
		}
	}
}
