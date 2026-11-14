package tree

import (
	"bytes"
	"cmp"
	"container/heap"
	"context"
	"path"
	"slices"
	"strings"
	"unicode"
	"unicode/utf8"
)

// FindLargest searches every attached name and returns at most limit matches,
// ordered by allocated bytes, then scan ID. It retains only the requested
// number of IDs rather than truncating the candidates before ranking them.
func (t *Tree) FindLargest(ctx context.Context, pattern string, limit int) ([]ID, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if limit <= 0 {
		return nil, nil
	}
	t.mu.RLock()
	defer t.mu.RUnlock()
	limit = min(limit, len(t.parent)-1)
	if limit == 0 {
		return nil, nil
	}
	h := &searchHeap{t: t, ids: make([]ID, 0, min(limit, 64))}
	glob := strings.ContainsAny(pattern, "*?[")
	prefix, suffix, simpleStar := simpleSearchStar(pattern)
	needle := []byte(strings.ToLower(pattern))
	var folded []byte
	visited := 0
	for id := ID(t.first[0]); id != None; id = t.nextSearchNode(id) {
		if visited%256 == 0 {
			if err := ctx.Err(); err != nil {
				return nil, err
			}
		}
		visited++
		name := t.name(id)
		var match bool
		if glob {
			if simpleStar {
				match = len(name) >= len(prefix)+len(suffix) && bytes.HasPrefix(name, prefix) && bytes.HasSuffix(name, suffix) && !bytes.ContainsRune(name, '/')
			} else {
				match, _ = path.Match(pattern, string(name))
			}
		} else {
			folded = appendLowerName(folded[:0], name)
			match = bytes.Contains(folded, needle)
		}
		if !match {
			continue
		}
		if len(h.ids) < limit {
			heap.Push(h, id)
		} else if t.searchWorse(h.ids[0], id) {
			h.ids[0] = id
			heap.Fix(h, 0)
		}
	}
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	slices.SortFunc(h.ids, func(a, b ID) int {
		if c := cmp.Compare(t.alloc[b], t.alloc[a]); c != 0 {
			return c
		}
		return cmp.Compare(a, b)
	})
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	return h.ids, nil
}

// A single star between literal bytes needs no repeated glob parsing.
// Other patterns retain path.Match's bracket, escape and rune semantics.
func simpleSearchStar(pattern string) (prefix, suffix []byte, ok bool) {
	before, after, found := strings.Cut(pattern, "*")
	if !found || strings.Contains(after, "*") || strings.ContainsAny(pattern, "?[\\/") {
		return nil, nil, false
	}
	return []byte(before), []byte(after), true
}

// nextSearchNode walks attached links without a per-directory traversal stack.
// All search helpers run under the caller's single read lock.
func (t *Tree) nextSearchNode(id ID) ID {
	if child := ID(t.first[id]); child != None {
		return child
	}
	for id != 0 && ID(t.next[id]) == None {
		id = ID(t.parent[id])
	}
	if id == 0 {
		return None
	}
	return ID(t.next[id])
}

func (t *Tree) searchWorse(a, b ID) bool {
	return t.alloc[a] < t.alloc[b] || (t.alloc[a] == t.alloc[b] && a > b)
}

type searchHeap struct {
	t   *Tree
	ids []ID
}

func (h *searchHeap) Len() int           { return len(h.ids) }
func (h *searchHeap) Less(i, j int) bool { return h.t.searchWorse(h.ids[i], h.ids[j]) }
func (h *searchHeap) Swap(i, j int)      { h.ids[i], h.ids[j] = h.ids[j], h.ids[i] }
func (h *searchHeap) Push(value any)     { h.ids = append(h.ids, value.(ID)) }
func (h *searchHeap) Pop() any {
	last := h.ids[len(h.ids)-1]
	h.ids = h.ids[:len(h.ids)-1]
	return last
}

// appendLowerName has the same simple Unicode lowercasing as bytes.ToLower,
// while reusing one query-owned buffer for the names in the arena.
func appendLowerName(dst, name []byte) []byte {
	for len(name) > 0 {
		if c := name[0]; c < utf8.RuneSelf {
			if c >= 'A' && c <= 'Z' {
				c += 'a' - 'A'
			}
			dst = append(dst, c)
			name = name[1:]
		} else {
			r, width := utf8.DecodeRune(name)
			dst = utf8.AppendRune(dst, unicode.ToLower(r))
			name = name[width:]
		}
	}
	return dst
}
