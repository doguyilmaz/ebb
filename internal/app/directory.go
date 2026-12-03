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
	canRank := func(alloc uint64, onlineOnly bool, issue, liveName string) bool {
		if kept.Len() < limit {
			return true
		}
		last := kept[0]
		if (issue == "") != (last.RecordedIssue == "") {
			return issue == ""
		}
		if onlineOnly != last.OnlineOnly {
			return !onlineOnly
		}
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
	// Index the saved rows once. A cloud provider can evict a file after the
	// scan, so rank these rows only after reading current directory metadata.
	type savedEntry struct {
		alloc      uint64
		node       tree.ID
		kind       tree.Kind
		mtime      int64
		issue      directoryObservation
		onlineOnly bool
	}
	stored := make(map[string]savedEntry, len(children))
	for _, child := range children {
		if err := ctx.Err(); err != nil {
			return out, err
		}
		n := r.Tree.Node(child)
		stored[n.Name] = savedEntry{node: child, alloc: n.Alloc, kind: n.Kind, mtime: n.OwnMtime, issue: directoryMissing}
	}
	rel, err := filepath.Rel(r.Tree.RootPath(), real)
	if err != nil {
		return out, err
	}
	err = visit(ctx, rel, func(e walk.DirectoryEntry) error {
		recorded, saved := stored[e.Name]
		if e.Err != nil {
			out.Unreadable++
			if saved {
				recorded.issue = directoryUnreadable
				stored[e.Name] = recorded
			}
			return nil
		}
		if saved {
			recorded.issue = directoryCurrent
			recorded.onlineOnly = e.OnlineOnly
			if recorded.kind != e.Kind || !e.OnlineOnly && !recorded.kind.MatchesListing(recorded.mtime, e.Kind, e.Modified) {
				recorded.issue = directoryChanged
			}
			stored[e.Name] = recorded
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
		if matches(e.Name) && canRank(alloc, e.OnlineOnly, "", e.Name) {
			add(liveDirectoryItem(filepath.Join(out.Path, e.Name), e))
		}
		return nil
	})
	if err != nil {
		return out, err
	}
	for name, recorded := range stored {
		if err := ctx.Err(); err != nil {
			return out, err
		}
		if recorded.issue == directoryChanged || recorded.issue == directoryMissing {
			out.Changed++
		}
		if matches(name) && canRank(recorded.alloc, recorded.onlineOnly, recorded.issue.reason(), "") {
			add(api.Item{Path: a.Links.Display(recordedPrefix + name), Name: name, Alloc: recorded.alloc, OnlineOnly: recorded.onlineOnly, RecordedIssue: recorded.issue.reason()})
		}
	}
	if len(kept) == 0 {
		return out, ctx.Err()
	}
	notes := a.Notes()
	protection := a.browseProtection()
	protection.cloud = protection.cloud.ForDirectory(out.Path)
	// Finish rows in place. Group the recorded rows first so findings are
	// attached only to the scan entries that supplied that evidence.
	out.Items = kept
	recorded := 0
	for index, item := range out.Items {
		if err := ctx.Err(); err != nil {
			return api.DirectoryResponse{}, err
		}
		entry, saved := stored[item.Name]
		if !saved {
			out.Items[index] = protection.item(item, r.Tree, id)
			continue
		}
		item = r.itemAtPath(entry.node, item.Path, notes)
		item.RecordedIssue = entry.issue.reason()
		item.OnlineOnly = entry.onlineOnly
		if entry.onlineOnly || entry.issue != directoryCurrent {
			item.Bytes = 0
		}
		out.Items[index] = out.Items[recorded]
		out.Items[recorded] = protection.item(item, r.Tree, entry.node)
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
	if (a.RecordedIssue == "") != (b.RecordedIssue == "") {
		return a.RecordedIssue == ""
	}
	if a.OnlineOnly != b.OnlineOnly {
		return !a.OnlineOnly
	}
	if a.Alloc != b.Alloc {
		return a.Alloc > b.Alloc
	}
	return a.Path < b.Path
}

// A recorded row starts missing until its exact name is seen in the listing.
type directoryObservation uint8

const (
	directoryMissing directoryObservation = iota
	directoryCurrent
	directoryChanged
	directoryUnreadable
)

func (state directoryObservation) reason() string {
	return [...]string{"missing", "", "changed", "unreadable"}[state]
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
