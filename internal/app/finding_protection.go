package app

import (
	"path/filepath"
	"slices"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
)

// This projection uses saved scan evidence, the current rules and mount access. Planning
// and execution still verify live identity, boundaries and actual actions.
type findingProtection struct {
	policy         browseProtection
	tree           *tree.Tree
	links          volume.Firmlinks
	syncRoots      map[string]struct{}
	syncContainers map[string]struct{}
}

func (p *findingProtection) project(view api.FindingView) api.FindingView {
	if !view.Actionable() || view.Safety == finding.System || view.Actions[0].Kind == "empty-trash" {
		return view // Empty Trash checks each child rather than removing its container.
	}
	reviewBytes := view.Bytes
	kept := 0
	for i, target := range view.Targets {
		reason := p.reason(target.Path)
		if reason == "" {
			continue
		}
		if kept == 0 {
			view.Targets = slices.Clone(view.Targets)
		}
		view.Targets[i].Protection = reason
		reviewBytes -= min(reviewBytes, target.Bytes)
		kept++
	}
	if kept > 0 {
		if kept == len(view.Targets) {
			reviewBytes = 0
		}
		view.Protection = &api.FindingProtection{KeptLocations: kept, ReviewBytes: reviewBytes}
	}
	return view
}

func (p *findingProtection) reason(path string) string {
	if !filepath.IsAbs(path) || filepath.Clean(path) != path {
		return ""
	}
	if p.policy.mounts.ReadOnly(path) {
		return "read-only"
	}
	if p.policy.cloud.Contains(path) {
		return "cloud"
	}
	if p.syncRoots == nil {
		p.indexSyncFolders()
	}
	var containsCloud bool
	if len(p.syncRoots) > 0 {
		real := p.links.Real(path)
		for current := real; ; current = filepath.Dir(current) {
			if _, found := p.syncRoots[current]; found {
				return "cloud"
			}
			if current == "/" {
				break
			}
		}
		_, containsCloud = p.syncContainers[real]
	}
	if rule := p.policy.ruleReason(path, false); rule != "" {
		return rule
	}
	if containsCloud {
		return "contains-cloud"
	}
	return ""
}

func (p *findingProtection) indexSyncFolders() {
	p.syncRoots = make(map[string]struct{})
	p.syncContainers = make(map[string]struct{})
	root := filepath.Clean(p.tree.RootPath())
	for _, path := range p.tree.FolderPathsWithFlag(tree.FlagSyncRoot) {
		path = filepath.Clean(path)
		if !within(path, root) {
			continue
		}
		p.syncRoots[path] = struct{}{}
		for path != root {
			path = filepath.Dir(path)
			if _, found := p.syncContainers[path]; found {
				break
			}
			p.syncContainers[path] = struct{}{}
		}
	}
}
