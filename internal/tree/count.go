package tree

// DirectoryCount counts visible directory entries, including the root, without
// materializing node names. Detached subtrees do not contribute, even before
// compaction. Ignored or unreadable entries still exist in the visible tree.
func (t *Tree) DirectoryCount() uint64 {
	t.mu.RLock()
	defer t.mu.RUnlock()
	var count uint64
	stack := []ID{t.Root()}
	for len(stack) > 0 {
		id := stack[len(stack)-1]
		stack = stack[:len(stack)-1]
		count++
		for child := ID(t.first[id]); child != None; child = ID(t.next[child]) {
			if t.kind[child] == KindDir {
				stack = append(stack, child)
			}
		}
	}
	return count
}
