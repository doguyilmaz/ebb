package app

import (
	"path/filepath"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
)

type browseProtection struct {
	cloud  clean.CloudLocations
	rules  clean.ProtectionRules
	tops   clean.TopFolders
	mounts volume.MountAccess
}

func (a *App) browseProtection() browseProtection {
	home := a.Env.Home()
	return browseProtection{
		cloud:  clean.KnownCloudLocations(home),
		rules:  clean.NewProtectionRules(home, a.reloadConfig().Clean.Protect),
		tops:   clean.Guard{Home: home}.TopFolders(),
		mounts: volume.CurrentMountAccess(a.Links),
	}
}

func (p browseProtection) forDirectory(dir string) browseProtection {
	p.cloud = p.cloud.ForDirectory(dir)
	p.tops = p.tops.ForDirectory(dir)
	return p
}

func (p browseProtection) ruleReason(path string, folder bool) string {
	if p.cloud.ContainsRegisteredFolder(path) {
		return "contains-cloud"
	}
	if match := p.rules.Match(path); match.Pattern != "" {
		if match.Contains {
			return "contains-rule"
		}
		return "rule"
	}
	if folder && p.tops.ContainsFolder(path) {
		return "top-level"
	}
	return ""
}

func (p browseProtection) item(item api.Item, t *tree.Tree, id tree.ID) api.Item {
	item.CloudProtected = p.cloud.Contains(item.Path) || t.FlagAbove(id, tree.FlagSyncRoot)
	item.RuleProtection = p.ruleReason(item.Path, item.Kind == "dir")
	item.ReadOnlyVolume = p.mounts.ReadOnly(item.Path)
	return item
}

// Only concrete chart entries get an eligibility hint. A merged chart bucket
// may hold paths from different scopes and already opens the actual file list.
func (p browseProtection) slice(node *tree.SliceNode, path string, t *tree.Tree, inherited bool) {
	node.CloudProtected = inherited || p.cloud.Contains(path) || t.Node(node.ID).Flags&tree.FlagSyncRoot != 0
	node.RuleProtection = p.ruleReason(path, node.Kind == tree.KindDir)
	node.ReadOnlyVolume = p.mounts.ReadOnly(path)
	for _, child := range node.Children {
		if child.ID != tree.None && child.Kind != tree.KindSmall {
			p.slice(child, filepath.Join(path, child.Name), t, node.CloudProtected)
		}
	}
}
