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
	glob := strings.ContainsAny(pattern, "*?[")
	var matcher searchGlob
	var needle []byte
	var asciiNeedle bool
	if glob {
		var valid bool
		matcher, valid = compileSearchGlob(pattern)
		if !valid {
			return nil, ctx.Err()
		}
	} else {
		needle = []byte(strings.ToLower(pattern))
		asciiNeedle = isSearchASCII(needle)
	}
	t.mu.RLock()
	defer t.mu.RUnlock()
	limit = min(limit, len(t.parent)-1)
	if limit == 0 {
		return nil, nil
	}
	h := &searchHeap{t: t, ids: make([]ID, 0, min(limit, 64))}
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
			match = matcher.matches(name)
		} else {
			match = searchNameContains(name, needle, asciiNeedle, &folded)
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

func searchNameContains(name, needle []byte, asciiNeedle bool, folded *[]byte) bool {
	if len(needle) == 0 {
		return true
	}
	// A verbatim lowercase ASCII match survives Unicode lowercasing.
	// Skip this probe when the first byte already calls for folding.
	if asciiNeedle && len(name) > 0 && !searchByteNeedsFolding(name[0]) && bytes.Contains(name, needle) {
		return true
	}
	for i, c := range name {
		if searchByteNeedsFolding(c) {
			prefix := append((*folded)[:0], name[:i]...)
			*folded = appendLowerName(prefix, name[i:])
			return bytes.Contains(*folded, needle)
		}
	}
	// A name containing only unchanged ASCII cannot match a non-ASCII needle.
	return false
}

func searchByteNeedsFolding(c byte) bool {
	return c >= utf8.RuneSelf || ('A' <= c && c <= 'Z')
}

type searchGlob struct {
	pattern string
	prefix  []byte
	suffix  []byte
	star    bool
	tail    string
	width   int
}

func compileSearchGlob(pattern string) (searchGlob, bool) {
	if prefix, suffix, ok := simpleSearchStar(pattern); ok {
		return searchGlob{prefix: prefix, suffix: suffix, star: true}, true
	}
	if _, err := path.Match(pattern, ""); err != nil {
		return searchGlob{}, false
	}
	// Stop at syntax even when a metacharacter in the middle is escaped.
	// The bytes outside these boundaries must be literal in every match.
	first := strings.IndexAny(pattern, "*?[\\")
	last := strings.LastIndexAny(pattern, "*?[]\\")
	matcher := searchGlob{pattern: pattern, prefix: []byte(pattern[:first]), suffix: []byte(pattern[last+1:])}
	if pattern[0] == '*' {
		matcher.tail = strings.TrimLeft(pattern, "*")
		matcher.width = fixedASCIITailWidth(matcher.tail)
	}
	return matcher, true
}

func (g searchGlob) matches(name []byte) bool {
	if len(name) < len(g.prefix)+len(g.suffix) || !bytes.HasPrefix(name, g.prefix) || !bytes.HasSuffix(name, g.suffix) {
		return false
	}
	if g.star {
		return bytes.IndexByte(name, '/') < 0
	}
	if g.width > 0 {
		start := len(name) - g.width
		if start < 0 {
			return false
		}
		// Every token consumes one byte in an ASCII suffix. A star can
		// start inside a multibyte rune, so leave other suffixes to Go.
		if isSearchASCII(name[start:]) {
			if bytes.IndexByte(name[:start], '/') >= 0 {
				return false
			}
			matched, _ := path.Match(g.tail, string(name[start:]))
			return matched
		}
	}
	matched, _ := path.Match(g.pattern, string(name))
	return matched
}

// The input has already passed path.Match syntax validation. With no escapes
// or inner stars, count a class, question mark, or ASCII literal as one token.
func fixedASCIITailWidth(tail string) int {
	if strings.ContainsAny(tail, "*\\") {
		return 0
	}
	width := 0
	for i := 0; i < len(tail); i++ {
		switch {
		case tail[i] == '[':
			i += 1 + strings.IndexByte(tail[i+1:], ']')
		case tail[i] >= utf8.RuneSelf:
			return 0
		}
		width++
	}
	return width
}

func isSearchASCII(name []byte) bool {
	for _, c := range name {
		if c >= utf8.RuneSelf {
			return false
		}
	}
	return true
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
