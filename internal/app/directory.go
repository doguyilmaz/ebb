package app

import (
	"container/heap"
	"context"
	"path/filepath"
	"slices"
	"strings"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// Directory adds live small-file metadata to the scan's stored children. The
// result is bounded; filtering happens before the limit, across the full folder.
func (a *App) Directory(ctx context.Context, path, query string, limit int) (api.DirectoryResponse, error) {
	r, id, err := a.Resolve(path)
	if err != nil {
		return api.DirectoryResponse{}, err
	}
	if r.Tree.Node(id).Kind != tree.KindDir {
		return api.DirectoryResponse{}, ErrNotInScan
	}
	limit = max(1, min(limit, 5000))
	real := r.Tree.Path(id)
	out := api.DirectoryResponse{Path: a.Links.Display(real), Items: []api.Item{}}
	query = strings.ToLower(query)
	kept := &directoryHeap{}
	add := func(item api.Item) {
		out.Total++
		if !strings.Contains(strings.ToLower(item.Name), query) {
			return
		}
		out.Matched++
		if kept.Len() < limit {
			heap.Push(kept, item)
		} else if directoryBefore(item, (*kept)[0]) {
			(*kept)[0] = item
			heap.Fix(kept, 0)
		}
	}
	notes := a.Notes()
	for _, child := range r.Tree.Children(id) {
		if err := ctx.Err(); err != nil {
			return out, err
		}
		add(a.item(r, child, notes))
	}
	rel, err := filepath.Rel(r.Tree.RootPath(), real)
	if err != nil {
		return out, err
	}
	err = walk.VisitDirectory(ctx, r.Tree.RootPath(), rel, func(e walk.DirectoryEntry) error {
		if e.Err != nil {
			out.Unreadable++
			return nil
		}
		if _, stored := r.Tree.Lookup(filepath.Join(real, e.Name)); stored {
			return nil
		}
		if e.Kind != tree.KindFile || e.Alloc >= 1<<20 {
			out.Changed++
			return nil
		}
		add(api.Item{Path: filepath.Join(out.Path, e.Name), Name: e.Name, Kind: "file", Alloc: e.Alloc, Bytes: e.Reclaimable(), Files: 1, Modified: e.Modified})
		return nil
	})
	if err != nil {
		return out, err
	}
	out.Items = []api.Item(*kept)
	slices.SortFunc(out.Items, func(a, b api.Item) int {
		if directoryBefore(a, b) {
			return -1
		}
		if directoryBefore(b, a) {
			return 1
		}
		return 0
	})
	out.Truncated = out.Matched > len(out.Items)
	return out, nil
}

func directoryBefore(a, b api.Item) bool {
	if a.Alloc != b.Alloc {
		return a.Alloc > b.Alloc
	}
	return a.Path < b.Path
}

type directoryHeap []api.Item

func (h directoryHeap) Len() int           { return len(h) }
func (h directoryHeap) Less(i, j int) bool { return directoryBefore(h[j], h[i]) }
func (h directoryHeap) Swap(i, j int)      { h[i], h[j] = h[j], h[i] }
func (h *directoryHeap) Push(x any)        { *h = append(*h, x.(api.Item)) }
func (h *directoryHeap) Pop() any {
	old := *h
	last := old[len(old)-1]
	*h = old[:len(old)-1]
	return last
}
