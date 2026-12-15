// Package tree holds a scanned file system as a pointer-free arena: parallel
// slices indexed by node ID, so millions of nodes cost the garbage collector
// nothing to scan. A single writer appends nodes; sizes propagate up the
// ancestor chain as they arrive, so partial totals are always consistent.
package tree

import (
	"bytes"
	"cmp"
	"math"
	"slices"
	"strings"
	"sync"
)

type ID uint32

const None ID = ^ID(0)

type Kind uint8

const (
	KindDir Kind = iota
	KindFile
	KindLink
	KindOther
	KindSmall // virtual node in slices only
)

// MatchesListing compares the evidence kept in a saved scan with a current
// directory entry. Folder timestamps describe their contents and can change
// independently of the folder itself. This is not an inode identity check.
func (kind Kind) MatchesListing(savedMtime int64, current Kind, currentMtime int64) bool {
	return kind == current && (kind != KindFile || savedMtime == 0 || currentMtime == savedMtime)
}

type Flag uint8

const (
	FlagShared     Flag = 1 << iota // hardlink counted at another location
	FlagClone                       // may share blocks with another file (APFS clone)
	FlagMount                       // mount point, not descended
	FlagDenied                      // directory or some of its entries could not be read
	FlagSyncRoot                    // iCloud sync root
	FlagProject                     // directory contains a project marker file
	FlagPartial                     // only selected descendants inspected; not a complete removable folder
	FlagInspection                  // volatile inspection context; never a published disk snapshot
)

type Node struct {
	ID, Parent    ID
	Name          string
	Kind          Kind
	Flags         Flag
	Alloc, Unique uint64
	Logical       uint64
	Files         uint32
	MaxMtime      int64
	OwnMtime      int64
	SmallCount    uint32
	SmallAlloc    uint64
	Markers       uint16
}

// group is data shared by several directory entries: a hardlinked inode or a
// set of pure APFS clones. Its bytes count once, at first; lca is the lowest
// directory containing every copy seen so far.
type group struct {
	nlink uint32
	seen  uint32
	alloc uint64
	first ID
	lca   ID
}

type Tree struct {
	mu       sync.RWMutex
	rootPath string

	parent, first, next, nameOff []uint32
	nameLen, depth, markers      []uint16
	kind                         []Kind
	flags                        []Flag
	alloc, unique, logical       []uint64
	smallAlloc                   []uint64
	files, smallCount            []uint32
	maxMtime, ownMtime           []int64
	names                        []byte

	links  map[uint64]*group // hardlinked inodes
	clones map[uint64]*group // APFS clone groups by clone ID

	// Directories containing observed hardlinks or clones. Saved v3 trees do not store this index.
	sharedDirs map[ID]bool

	keptMu sync.Mutex
	kept   []uint64 // per node: shared bytes a copy outside keeps alive; nil = stale
}

type Writer struct{ t *Tree }

func New(rootPath string) *Tree {
	t := &Tree{rootPath: rootPath, links: map[uint64]*group{}, clones: map[uint64]*group{}}
	t.add(None, []byte(rootPath), KindDir, 0)
	return t
}

// Avoid repeatedly copying the same nodes as each column grows. For
// larger trees prefer append's smaller increments to limit retained slack.
func appendColumn[T any](column []T, value T) []T {
	if n := len(column); n == cap(column) && n >= 1024 && n <= 32<<10 {
		grown := make([]T, n, n*2)
		copy(grown, column)
		column = grown
	}
	return append(column, value)
}

func (t *Tree) add(parent ID, name []byte, k Kind, f Flag) ID {
	id := ID(len(t.parent))
	t.parent = appendColumn(t.parent, uint32(parent))
	t.first = appendColumn(t.first, uint32(None))
	t.next = appendColumn(t.next, uint32(None))
	t.nameOff = appendColumn(t.nameOff, uint32(len(t.names)))
	t.nameLen = appendColumn(t.nameLen, uint16(len(name)))
	var d uint16
	if parent != None {
		d = t.depth[parent] + 1
	}
	t.depth = appendColumn(t.depth, d)
	t.markers = appendColumn(t.markers, 0)
	t.names = append(t.names, name...)
	t.kind = appendColumn(t.kind, k)
	t.flags = appendColumn(t.flags, f)
	t.alloc = appendColumn(t.alloc, 0)
	t.unique = appendColumn(t.unique, 0)
	t.logical = appendColumn(t.logical, 0)
	t.smallAlloc = appendColumn(t.smallAlloc, 0)
	t.files = appendColumn(t.files, 0)
	t.smallCount = appendColumn(t.smallCount, 0)
	t.maxMtime = appendColumn(t.maxMtime, 0)
	t.ownMtime = appendColumn(t.ownMtime, 0)
	if parent != None {
		t.next[id] = t.first[parent]
		t.first[parent] = uint32(id)
	}
	return id
}

// grow adds bytes, file counts and the newest mtime to id and every ancestor.
func (t *Tree) grow(id ID, alloc, unique, logical uint64, files uint32, mtime int64) {
	for id != None {
		t.alloc[id] += alloc
		t.unique[id] += unique
		t.logical[id] += logical
		t.files[id] += files
		if mtime > t.maxMtime[id] {
			t.maxMtime[id] = mtime
		}
		id = ID(t.parent[id])
	}
}

// Write runs fn as the only writer; readers wait until it returns.
func (t *Tree) Write(fn func(w *Writer)) {
	t.mu.Lock()
	defer t.mu.Unlock()
	t.keptMu.Lock()
	t.kept = nil
	t.keptMu.Unlock()
	fn(&Writer{t})
}

func (w *Writer) AddDir(parent ID, name []byte, mtime int64, flags Flag) ID {
	t := w.t
	id := t.add(parent, name, KindDir, flags)
	t.ownMtime[id] = mtime
	t.grow(id, 0, 0, 0, 0, mtime)
	return id
}

func (w *Writer) AddFile(parent ID, name []byte, kind Kind, alloc, unique, logical uint64, mtime int64, flags Flag) ID {
	t := w.t
	id := t.add(parent, name, kind, flags)
	t.ownMtime[id] = mtime
	if mtime > t.ownMtime[parent] {
		t.ownMtime[parent] = mtime
	}
	var files uint32
	if kind == KindFile {
		files = 1
	}
	t.grow(id, alloc, unique, logical, files, mtime)
	return id
}

func (w *Writer) AddSmall(dir ID, count uint32, alloc, unique, logical uint64, maxMtime int64) {
	t := w.t
	t.smallCount[dir] += count
	t.smallAlloc[dir] += alloc
	if maxMtime > t.ownMtime[dir] {
		t.ownMtime[dir] = maxMtime
	}
	t.grow(dir, alloc, unique, logical, count, maxMtime)
}

func (w *Writer) SetFlags(id ID, f Flag) { w.t.flags[id] |= f }

// Link registers a file with nlink > 1. It returns true the first time the
// inode is seen; the caller then counts its bytes, otherwise adds the file
// with zero bytes and FlagShared.
func (w *Writer) Link(ino uint64, nlink uint32, alloc uint64, dir ID) bool {
	return w.t.register(w.t.links, ino, nlink, alloc, dir)
}

// Clone registers a file that is a pure APFS clone (refs files share one data
// stream). It returns true the first time the clone ID is seen; later copies
// keep their allocated bytes, as du counts them, but add no unique bytes.
func (w *Writer) Clone(cloneID uint64, refs uint32, alloc uint64, dir ID) bool {
	return w.t.register(w.t.clones, cloneID, refs, alloc, dir)
}

func (t *Tree) register(m map[uint64]*group, key uint64, n uint32, alloc uint64, dir ID) bool {
	folder := dir
	if t.kind[folder] != KindDir {
		folder = ID(t.parent[folder])
	}
	if t.sharedDirs == nil {
		t.sharedDirs = make(map[ID]bool)
	}
	t.sharedDirs[folder] = true
	if g, ok := m[key]; ok {
		g.seen++
		g.lca = t.lca(g.lca, dir)
		return false
	}
	m[key] = &group{nlink: n, seen: 1, alloc: alloc, first: dir, lca: dir}
	return true
}

func (t *Tree) lca(a, b ID) ID {
	for t.depth[a] > t.depth[b] {
		a = ID(t.parent[a])
	}
	for t.depth[b] > t.depth[a] {
		b = ID(t.parent[b])
	}
	for a != b {
		a, b = ID(t.parent[a]), ID(t.parent[b])
	}
	return a
}

// Finish orders every directory's children by allocated size, largest first.
func (t *Tree) Finish() {
	t.mu.Lock()
	defer t.mu.Unlock()
	var kids []ID
	for p := range t.first {
		kids = t.sortChildren(ID(p), kids)
	}
}

// FinishDirs orders the children of dirs and of every folder above them,
// whose order their new sizes may have changed; the rest stays as it was.
// Recompute ages from children before parents so deleted/replaced newest files
// cannot leave stale maximum timestamps in any ancestor.
func (t *Tree) FinishDirs(dirs []ID) {
	t.mu.Lock()
	defer t.mu.Unlock()
	done := map[ID]bool{}
	var affected []ID
	var kids []ID
	for _, d := range dirs {
		for p := d; p != None && !done[p]; p = ID(t.parent[p]) {
			done[p] = true
			affected = append(affected, p)
		}
	}
	slices.SortFunc(affected, func(a, b ID) int { return cmp.Compare(t.depth[b], t.depth[a]) })
	for _, p := range affected {
		mtime := t.ownMtime[p]
		for child := ID(t.first[p]); child != None; child = ID(t.next[child]) {
			mtime = max(mtime, t.maxMtime[child])
		}
		t.maxMtime[p] = mtime
		kids = t.sortChildren(p, kids)
	}
}

func (t *Tree) sortChildren(p ID, kids []ID) []ID {
	first := ID(t.first[p])
	if first == None || ID(t.next[first]) == None {
		return kids
	}
	compare := func(a, b ID) int {
		if c := cmp.Compare(t.alloc[b], t.alloc[a]); c != 0 {
			return c
		}
		return bytes.Compare(t.name(a), t.name(b))
	}
	// New entries are prepended. A name-ordered directory of equal-size
	// items therefore arrives in reverse order; a revisit may already be sorted.
	descents, split := 0, None
	descending := true
	count := 1
	for prev, c := first, ID(t.next[first]); c != None; prev, c = c, ID(t.next[c]) {
		count++
		if descents > 1 && !descending {
			continue // mixed order: only the buffer size remains to be determined
		}
		if compare(prev, c) > 0 {
			descents++
			split = prev
		} else {
			descending = false // never reverse equal items
		}
	}
	if descents == 0 {
		return kids
	}
	if descending {
		prev := None
		for c := first; c != None; {
			next := ID(t.next[c])
			t.next[c] = uint32(prev)
			prev, c = c, next
		}
		t.first[p] = uint32(prev)
		return kids
	}
	if descents == 1 {
		// One changed size or a newly prepended child can leave two sorted
		// runs. Merge their links without copying the rest of a wide folder.
		right := ID(t.next[split])
		t.next[split] = uint32(None)
		tail := &t.first[p]
		for first != None && right != None {
			var pick ID
			if compare(first, right) <= 0 {
				pick, first = first, ID(t.next[first])
			} else {
				pick, right = right, ID(t.next[right])
			}
			*tail = uint32(pick)
			tail = &t.next[pick]
		}
		if first == None {
			first = right
		}
		*tail = uint32(first)
		return kids
	}
	kids = slices.Grow(kids[:0], count)[:count]
	c := first
	for i := range kids {
		kids[i] = c
		c = ID(t.next[c])
	}
	slices.SortStableFunc(kids, compare)
	t.first[p] = uint32(kids[0])
	for i := range kids {
		nx := None
		if i+1 < len(kids) {
			nx = kids[i+1]
		}
		t.next[kids[i]] = uint32(nx)
	}
	return kids
}

func (t *Tree) name(id ID) []byte {
	off := t.nameOff[id]
	return t.names[off : off+uint32(t.nameLen[id])]
}

func (t *Tree) RootPath() string { return t.rootPath }
func (t *Tree) Root() ID         { return 0 }

func (t *Tree) Len() int {
	t.mu.RLock()
	defer t.mu.RUnlock()
	return len(t.parent)
}

func (t *Tree) Node(id ID) Node {
	t.mu.RLock()
	defer t.mu.RUnlock()
	return t.node(id)
}

func (t *Tree) node(id ID) Node {
	return Node{
		ID: id, Parent: ID(t.parent[id]), Name: string(t.name(id)), Kind: t.kind[id], Flags: t.flags[id],
		Alloc: t.alloc[id], Unique: t.unique[id], Logical: t.logical[id], Files: t.files[id],
		MaxMtime: t.maxMtime[id], OwnMtime: t.ownMtime[id], SmallCount: t.smallCount[id], SmallAlloc: t.smallAlloc[id],
		Markers: t.markers[id],
	}
}

func (t *Tree) Children(id ID) []ID {
	return t.FirstChildren(id, math.MaxInt)
}

// FirstChildren reads at most limit entries in the tree's stored child order.
func (t *Tree) FirstChildren(id ID, limit int) []ID {
	t.mu.RLock()
	defer t.mu.RUnlock()
	return t.children(id, limit)
}

func (t *Tree) children(id ID, limit int) []ID {
	var out []ID
	for c := ID(t.first[id]); c != None && len(out) < limit; c = ID(t.next[c]) {
		out = append(out, c)
	}
	return out
}

func (t *Tree) Path(id ID) string {
	t.mu.RLock()
	defer t.mu.RUnlock()
	return t.path(id)
}

func (t *Tree) path(id ID) string {
	if id == 0 {
		return t.rootPath
	}
	root := strings.TrimSuffix(t.rootPath, "/")
	length := len(root)
	var commonDepth [24]ID
	parts := commonDepth[:0]
	for ; id != 0; id = ID(t.parent[id]) {
		parts = append(parts, id)
		length += 1 + int(t.nameLen[id])
	}
	var b strings.Builder
	b.Grow(length)
	b.WriteString(root)
	for i := len(parts) - 1; i >= 0; i-- {
		b.WriteByte('/')
		b.Write(t.name(parts[i]))
	}
	return b.String()
}

// Lookup finds the node at an absolute path under RootPath.
func (t *Tree) Lookup(path string) (ID, bool) {
	t.mu.RLock()
	defer t.mu.RUnlock()
	return t.lookup(path)
}

func (t *Tree) lookup(path string) (ID, bool) {
	root := strings.TrimSuffix(t.rootPath, "/")
	if path == t.rootPath || path == root {
		return 0, true
	}
	rest, ok := strings.CutPrefix(path, root+"/")
	if !ok {
		return None, false
	}
	id := ID(0)
	for part := range strings.SplitSeq(strings.Trim(rest, "/"), "/") {
		found := None
		for c := ID(t.first[id]); c != None; c = ID(t.next[c]) {
			if string(t.name(c)) == part {
				found = c
				break
			}
		}
		if found == None {
			return None, false
		}
		id = found
	}
	return id, true
}

// IsAncestor reports whether a is b or lies above it.
func (t *Tree) IsAncestor(a, b ID) bool {
	t.mu.RLock()
	defer t.mu.RUnlock()
	return t.isAncestor(a, b)
}

func (t *Tree) isAncestor(a, b ID) bool {
	for ; b != None; b = ID(t.parent[b]) {
		if a == b {
			return true
		}
	}
	return false
}

// Reclaimable is what deleting id would free: its unique bytes, minus shared
// data (hardlinks, clone groups) counted inside id that another copy outside
// it keeps alive.
func (t *Tree) Reclaimable(id ID) uint64 {
	t.mu.RLock()
	defer t.mu.RUnlock()
	if len(t.links) == 0 && len(t.clones) == 0 {
		return t.unique[id]
	}
	t.keptMu.Lock()
	if t.kept == nil {
		t.kept = t.computeKept()
	}
	kept := t.kept[id]
	t.keptMu.Unlock()
	return t.unique[id] - min(kept, t.unique[id])
}

// computeKept charges each group's bytes to the directories between where
// they were counted and the lowest folder holding every copy; when copies
// live outside the scan, all the way to the root.
func (t *Tree) computeKept() []uint64 {
	kept := make([]uint64, len(t.parent))
	for _, m := range []map[uint64]*group{t.links, t.clones} {
		for _, g := range m {
			stop := None
			if g.seen >= g.nlink {
				stop = g.lca
			}
			for x := g.first; x != stop; x = ID(t.parent[x]) {
				kept[x] += g.alloc
			}
		}
	}
	return kept
}

// Linked and Cloned report whether a hardlinked inode or clone ID was seen.
func (w *Writer) Linked(ino uint64) bool     { _, ok := w.t.links[ino]; return ok }
func (w *Writer) Cloned(cloneID uint64) bool { _, ok := w.t.clones[cloneID]; return ok }

// Remove takes id out of the tree after it was deleted from disk: its sizes
// leave every ancestor and it is detached from its parent, so removing it (or
// anything below it) again changes nothing.
func (w *Writer) Remove(id ID) {
	t := w.t
	if id == 0 || !t.attached(id) {
		return
	}
	n := t.node(id)
	parent := ID(t.parent[id])
	for p := parent; p != None; p = ID(t.parent[p]) {
		t.alloc[p] -= min(n.Alloc, t.alloc[p])
		t.unique[p] -= min(n.Unique, t.unique[p])
		t.logical[p] -= min(n.Logical, t.logical[p])
		t.files[p] -= min(n.Files, t.files[p])
	}
	t.parent[id] = uint32(None)
	if ID(t.first[parent]) == id {
		t.first[parent] = t.next[id]
		return
	}
	for c := ID(t.first[parent]); c != None; c = ID(t.next[c]) {
		if ID(t.next[c]) == id {
			t.next[c] = t.next[id]
			return
		}
	}
}

// attached reports whether id still hangs below the root.
func (t *Tree) attached(id ID) bool {
	for ; id != 0; id = ID(t.parent[id]) {
		if ID(t.parent[id]) == None {
			return false
		}
	}
	return true
}
