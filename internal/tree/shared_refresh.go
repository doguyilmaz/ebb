package tree

// SharedRefresh holds the baseline evidence while the walker builds fresh
// group counts from the actual directory listings on its private working tree.
type SharedRefresh struct {
	links, clones map[uint64]*group
	dirs          map[ID]bool
}

func (t *Tree) HasSharedGroups() bool {
	t.mu.RLock()
	defer t.mu.RUnlock()
	return len(t.links) != 0 || len(t.clones) != 0
}

func (t *Tree) BeginSharedRefresh() (*SharedRefresh, bool) {
	t.mu.Lock()
	defer t.mu.Unlock()
	if t.sharedDirs == nil && (len(t.links) != 0 || len(t.clones) != 0) {
		// A saved v3 group records its common ancestor, not all member directories.
		return nil, false
	}
	old := &SharedRefresh{links: t.links, clones: t.clones, dirs: t.sharedDirs}
	t.links, t.clones, t.sharedDirs = make(map[uint64]*group), make(map[uint64]*group), nil
	t.keptMu.Lock()
	t.kept = nil
	t.keptMu.Unlock()
	return old, true
}

// FinishSharedRefresh combines disjoint evidence only. The caller discards
// the working tree and walks the same bound root if a group straddles the
// refreshed and untouched regions or has an unaccounted new member.
func (t *Tree) FinishSharedRefresh(old *SharedRefresh, listed []ID, partial bool) bool {
	t.mu.Lock()
	defer t.mu.Unlock()
	if len(old.links)+len(old.clones)+len(t.links)+len(t.clones) == 0 {
		return true
	}
	if partial {
		return false
	}
	for dir := range t.sharedDirs {
		if !t.attached(dir) {
			return false
		}
	}
	visited := make(map[ID]bool, len(listed))
	for _, id := range listed {
		visited[id] = true
	}
	pairs := [2][2]map[uint64]*group{{old.links, t.links}, {old.clones, t.clones}}
	for _, pair := range pairs {
		for key, g := range pair[1] {
			// A previously ordinary file in an untouched directory may
			// now share its blocks with this new entry.
			if pair[0][key] == nil && g.seen < g.nlink {
				return false
			}
		}
	}
	covered := 0
	for dir := range old.dirs {
		if !t.attached(dir) {
			return false
		}
		if visited[dir] {
			covered++
		}
	}
	t.keptMu.Lock()
	t.kept = nil
	t.keptMu.Unlock()
	if covered == len(old.dirs) {
		// All old member directories were listed; the new tables are complete.
		return true
	}
	touched, untouched := map[ID]bool{}, map[ID]bool{}
	if covered > 0 {
		for dir := range old.dirs {
			set := untouched
			if visited[dir] {
				set = touched
			}
			for id := dir; id != None && !set[id]; id = ID(t.parent[id]) {
				set[id] = true
			}
		}
	}
	for _, pair := range pairs {
		previous, fresh := pair[0], pair[1]
		if covered == 0 {
			// Keep unrelated groups without visiting every baseline record.
			for key := range fresh {
				if previous[key] != nil {
					return false
				}
			}
		} else {
			for key, g := range previous {
				relisted := touched[g.lca]
				if t.kind[g.lca] != KindDir {
					relisted = visited[ID(t.parent[g.lca])]
				} else if relisted && untouched[g.lca] {
					// The common ancestor contains both read and unread members.
					return false
				}
				if relisted {
					delete(previous, key)
				} else if fresh[key] != nil {
					return false
				}
			}
		}
		for key, g := range fresh {
			previous[key] = g
		}
	}
	for dir := range old.dirs {
		if visited[dir] {
			delete(old.dirs, dir)
		}
	}
	for dir := range t.sharedDirs {
		old.dirs[dir] = true
	}
	t.links, t.clones, t.sharedDirs = old.links, old.clones, old.dirs
	return true
}
