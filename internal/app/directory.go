package app

import (
	"container/heap"
	"context"
	"path/filepath"
	"slices"
	"strings"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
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
	add := func(item api.Item, node tree.ID) {
		out.Total++
		if !strings.Contains(strings.ToLower(item.Name), query) {
			return
		}
		out.Matched++
		candidate := directoryItem{Item: item, node: node}
		if kept.Len() < limit {
			heap.Push(kept, candidate)
		} else if directoryBefore(item, (*kept)[0].Item) {
			(*kept)[0] = candidate
			heap.Fix(kept, 0)
		}
	}
	notes := a.Notes()
	for _, child := range r.Tree.Children(id) {
		if err := ctx.Err(); err != nil {
			return out, err
		}
		add(a.item(r, child, notes), child)
	}
	rel, err := filepath.Rel(r.Tree.RootPath(), real)
	if err != nil {
		return out, err
	}
	err = r.visitDirectory(ctx, rel, func(e walk.DirectoryEntry) error {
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
		add(api.Item{Path: filepath.Join(out.Path, e.Name), Name: e.Name, Kind: "file", Alloc: e.Alloc, Bytes: e.Reclaimable(), Files: 1, Modified: e.Modified}, id)
		return nil
	})
	if err != nil {
		return out, err
	}
	locations := clean.KnownCloudLocations(a.Env.Home())
	out.Items = make([]api.Item, 0, kept.Len())
	for _, candidate := range *kept {
		out.Items = append(out.Items, projectCloudProtection(candidate.Item, locations, r.Tree, candidate.node))
	}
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

func (r *ScanResult) visitDirectory(ctx context.Context, relative string, visit func(walk.DirectoryEntry) error) error {
	root := r.Tree.RootPath()
	if r.Meta.RootIdentity != "" {
		return walk.VisitBoundDirectory(ctx, root, relative, r.Meta.RootIdentity, visit)
	}
	return walk.VisitDirectory(ctx, root, relative, visit)
}

func directoryBefore(a, b api.Item) bool {
	if a.Alloc != b.Alloc {
		return a.Alloc > b.Alloc
	}
	return a.Path < b.Path
}

type directoryItem struct {
	api.Item
	node tree.ID
}

type directoryHeap []directoryItem

func (h directoryHeap) Len() int           { return len(h) }
func (h directoryHeap) Less(i, j int) bool { return directoryBefore(h[j].Item, h[i].Item) }
func (h directoryHeap) Swap(i, j int)      { h[i], h[j] = h[j], h[i] }
func (h *directoryHeap) Push(x any)        { *h = append(*h, x.(directoryItem)) }
func (h *directoryHeap) Pop() any {
	old := *h
	last := old[len(old)-1]
	*h = old[:len(old)-1]
	return last
}
