package tree

import (
	"maps"
	"slices"
)

// Copy returns an independent working tree. Published scan results keep their
// node identities and totals while this copy is refreshed or compacted.
// Derived reclaimability caches are rebuilt on demand instead of duplicated.
func (t *Tree) Copy() *Tree {
	t.mu.RLock()
	defer t.mu.RUnlock()
	out := &Tree{
		rootPath: t.rootPath, sharedDirs: maps.Clone(t.sharedDirs),
		parent: slices.Clone(t.parent), first: slices.Clone(t.first), next: slices.Clone(t.next), nameOff: slices.Clone(t.nameOff),
		nameLen: slices.Clone(t.nameLen), depth: slices.Clone(t.depth), markers: slices.Clone(t.markers),
		kind: slices.Clone(t.kind), flags: slices.Clone(t.flags), alloc: slices.Clone(t.alloc), unique: slices.Clone(t.unique), logical: slices.Clone(t.logical),
		smallAlloc: slices.Clone(t.smallAlloc), files: slices.Clone(t.files), smallCount: slices.Clone(t.smallCount),
		maxMtime: slices.Clone(t.maxMtime), ownMtime: slices.Clone(t.ownMtime), names: slices.Clone(t.names),
		links: make(map[uint64]*group, len(t.links)), clones: make(map[uint64]*group, len(t.clones)),
	}
	for _, pair := range [][2]map[uint64]*group{{t.links, out.links}, {t.clones, out.clones}} {
		for key, value := range pair[0] {
			copy := *value
			pair[1][key] = &copy
		}
	}
	return out
}
