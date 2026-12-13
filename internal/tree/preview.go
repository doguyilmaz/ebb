package tree

import (
	"context"
	"strings"
)

// FolderPreview holds only display values from the growing tree. Row IDs
// are local to this walk and carry no authority to act on a file.
type FolderPreview struct {
	ID      ID           `json:"id"`
	Bytes   uint64       `json:"bytes"`
	Files   uint32       `json:"files"`
	Matches int          `json:"matches"`
	Folders []PreviewRow `json:"folders"`
}

type PreviewRow struct {
	ID    ID     `json:"id"`
	Name  string `json:"name"`
	Bytes uint64 `json:"bytes"`
}

// Preview samples the largest contributing folders without copying the
// entire listing. Skip a sample when the builder is updating or sorting.
func (t *Tree) Preview(ctx context.Context, id ID, filter string) *FolderPreview {
	needle := []byte(strings.ToLower(filter))
	ascii := isSearchASCII(needle)
	var folded []byte
	if ctx.Err() != nil || !t.mu.TryRLock() {
		return nil
	}
	defer t.mu.RUnlock()
	if uint64(id) >= uint64(len(t.kind)) || t.kind[id] != KindDir || !t.attached(id) {
		return nil
	}
	var top [5]ID
	count, visited, matches := 0, 0, 0
	for c := ID(t.first[id]); c != None; c = ID(t.next[c]) {
		visited++
		if visited&255 == 0 && ctx.Err() != nil {
			return nil
		}
		if t.kind[c] != KindDir || t.alloc[c] == 0 {
			continue
		}
		if len(needle) > 0 && !searchNameContains(t.name(c), needle, ascii, &folded) {
			continue
		}
		matches++
		at := count
		// New children are prepended. Prefer the earlier ID on a tie so
		// equal-sized arrivals do not replace the targets under the pointer.
		for at > 0 {
			prev := top[at-1]
			if t.alloc[prev] > t.alloc[c] || (t.alloc[prev] == t.alloc[c] && prev < c) {
				break
			}
			at--
		}
		if at == len(top) {
			continue
		}
		count = min(count+1, len(top))
		copy(top[at+1:count], top[at:count-1])
		top[at] = c
	}
	out := &FolderPreview{ID: id, Bytes: t.alloc[id], Files: t.files[id], Matches: matches, Folders: make([]PreviewRow, count)}
	for i, c := range top[:count] {
		out.Folders[i] = PreviewRow{ID: c, Name: string(t.name(c)), Bytes: t.alloc[c]}
	}
	return out
}
