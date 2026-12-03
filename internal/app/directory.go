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
	r, id, err := a.resolve(ctx, path)
	if err != nil {
		return api.DirectoryResponse{}, err
	}
	if r.Tree.Node(id).Kind != tree.KindDir {
		return api.DirectoryResponse{}, ErrNotInScan
	}
	return a.directory(ctx, r, id, query, max(1, min(limit, 5000)), r.visitDirectory)
}

func (a *App) directory(ctx context.Context, r *ScanResult, id tree.ID, query string, limit int,
	visit func(context.Context, string, func(walk.DirectoryEntry) error) error) (api.DirectoryResponse, error) {
	real := r.Tree.Path(id)
	out := api.DirectoryResponse{Path: a.Links.Display(real), Items: []api.Item{}}
	livePrefix := strings.TrimSuffix(filepath.Clean(out.Path), "/") + "/"
	query = strings.ToLower(query)
	children := r.Tree.Children(id)
	// Unfiltered saved children are certain candidates. Searches and live-only
	// folders grow with actual matches rather than the requested maximum.
	capacity := 0
	if query == "" {
		capacity = min(limit, len(children))
	}
	kept := make(directoryHeap, 0, capacity)
	matches := func(name string) bool {
		out.Total++
		if query != "" && !strings.Contains(strings.ToLower(name), query) {
			return false
		}
		out.Matched++
		return true
	}
	add := func(item api.Item) {
		if kept.Len() < limit {
			kept = append(kept, item)
			if len(kept) == limit {
				heap.Init(&kept)
			}
		} else if directoryBefore(item, kept[0]) {
			kept[0] = item
			heap.Fix(&kept, 0)
		}
	}
	canRank := func(alloc uint64, liveName string) bool {
		if kept.Len() < limit {
			return true
		}
		last := kept[0]
		if alloc != last.Alloc {
			return alloc > last.Alloc
		}
		if liveName != "" {
			// A direct entry's name gives the same path order when both
			// paths share this prefix. A firmlink can map a stored row
			// outside it, so those ties still use the full displayed path.
			if lastName, common := strings.CutPrefix(last.Path, livePrefix); common {
				return liveName < lastName
			}
		}
		return true
	}
	// A direct child's recorded path uses this same prefix. Preserve the
	// full display-path tie breaker, including firmlinks that start below real.
	recordedPrefix := real + "/"
	if id == r.Tree.Root() {
		recordedPrefix = strings.TrimSuffix(real, "/") + "/"
	}
	// Each live entry is a direct child of this directory. Index the saved
	// names once instead of walking the tree for each live name.
	stored := make(map[string]tree.ID, len(children))
	for _, child := range children {
		if err := ctx.Err(); err != nil {
			return out, err
		}
		n := r.Tree.Node(child)
		stored[n.Name] = child
		if matches(n.Name) && canRank(n.Alloc, "") {
			add(api.Item{Path: a.Links.Display(recordedPrefix + n.Name), Name: n.Name, Alloc: n.Alloc})
		}
	}
	rel, err := filepath.Rel(r.Tree.RootPath(), real)
	if err != nil {
		return out, err
	}
	// Only the retained recorded candidates can appear in the response. Build
	// this bounded lookup on demand when the folder contains placeholders.
	var recordedOnlineOnly map[string]bool
	err = visit(ctx, rel, func(e walk.DirectoryEntry) error {
		if e.Err != nil {
			out.Unreadable++
			return nil
		}
		if _, seen := stored[e.Name]; seen {
			if e.OnlineOnly {
				if recordedOnlineOnly == nil {
					recordedOnlineOnly = make(map[string]bool, kept.Len())
					for _, candidate := range kept {
						if _, saved := stored[candidate.Name]; saved {
							recordedOnlineOnly[candidate.Name] = false
						}
					}
				}
				if _, retained := recordedOnlineOnly[e.Name]; retained {
					recordedOnlineOnly[e.Name] = true
				}
			}
			return nil
		}
		if !canListLiveDirectoryItem(e) {
			out.Changed++
			return nil
		}
		alloc := e.Alloc
		if e.OnlineOnly {
			alloc = 0
		}
		if matches(e.Name) && canRank(alloc, e.Name) {
			add(liveDirectoryItem(filepath.Join(out.Path, e.Name), e))
		}
		return nil
	})
	if err != nil {
		return out, err
	}
	if len(kept) == 0 {
		return out, ctx.Err()
	}
	notes := a.Notes()
	protection := a.browseProtection()
	// Finish rows in place. Group the recorded rows first so findings are
	// attached only to the scan entries that supplied that evidence.
	out.Items = kept
	recorded := 0
	for index, item := range out.Items {
		if err := ctx.Err(); err != nil {
			return api.DirectoryResponse{}, err
		}
		node, saved := stored[item.Name]
		if !saved {
			out.Items[index] = protection.item(item, r.Tree, id)
			continue
		}
		item = r.itemAtPath(node, item.Path, notes)
		if recordedOnlineOnly[item.Name] {
			item.OnlineOnly = true
			item.Bytes = 0
		}
		out.Items[index] = out.Items[recorded]
		out.Items[recorded] = protection.item(item, r.Tree, node)
		recorded++
	}
	if err := attachItemFindings(ctx, out.Items[:recorded], a.findings(r)); err != nil {
		return api.DirectoryResponse{}, err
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
