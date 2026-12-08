package tree

// RetainedBytes estimates this arena's retained capacity for cache admission.
// Map entries are conservatively charged 128 bytes each. It is not process RSS
// or a bound on transient reader/allocator/framework memory during a scan.
func (t *Tree) RetainedBytes() uint64 {
	t.mu.RLock()
	defer t.mu.RUnlock()
	t.keptMu.Lock()
	defer t.keptMu.Unlock()
	return uint64(4*(cap(t.parent)+cap(t.first)+cap(t.next)+cap(t.nameOff)+cap(t.files)+cap(t.smallCount)) +
		2*(cap(t.nameLen)+cap(t.depth)+cap(t.markers)) + cap(t.kind) + cap(t.flags) +
		8*(cap(t.alloc)+cap(t.unique)+cap(t.logical)+cap(t.smallAlloc)+cap(t.maxMtime)+cap(t.ownMtime)+cap(t.kept)) +
		cap(t.names) + 32*len(t.sharedDirs) + 128*(len(t.links)+len(t.clones)))
}
