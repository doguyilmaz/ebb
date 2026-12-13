package tree

import "context"

// FolderPreview holds only display values from the growing tree. Row IDs
// are local to this walk and carry no authority to act on a file.
type FolderPreview struct {
	ID      ID           `json:"id"`
	Bytes   uint64       `json:"bytes"`
	Files   uint32       `json:"files"`
	Folders []PreviewRow `json:"folders"`
}

type PreviewRow struct {
	ID    ID     `json:"id"`
	Name  string `json:"name"`
	Bytes uint64 `json:"bytes"`
}

// Preview samples the largest contributing folders without copying the
// entire listing. Skip a sample when the builder is updating or sorting.
func (t *Tree) Preview(ctx context.Context, id ID) *FolderPreview {
	if ctx.Err() != nil || !t.mu.TryRLock() {
		return nil
	}
	defer t.mu.RUnlock()
	if uint64(id) >= uint64(len(t.kind)) || t.kind[id] != KindDir || !t.attached(id) {
		return nil
	}
	var top [5]ID
	count, visited := 0, 0
	for c := ID(t.first[id]); c != None; c = ID(t.next[c]) {
		visited++
		if visited&255 == 0 && ctx.Err() != nil {
			return nil
		}
		if t.kind[c] != KindDir || t.alloc[c] == 0 {
			continue
		}
		at := count
		for at > 0 && t.alloc[top[at-1]] < t.alloc[c] {
			at--
		}
		if at == len(top) {
			continue
		}
		count = min(count+1, len(top))
		copy(top[at+1:count], top[at:count-1])
		top[at] = c
	}
	out := &FolderPreview{ID: id, Bytes: t.alloc[id], Files: t.files[id], Folders: make([]PreviewRow, count)}
	for i, c := range top[:count] {
		out.Folders[i] = PreviewRow{ID: c, Name: string(t.name(c)), Bytes: t.alloc[c]}
	}
	return out
}
