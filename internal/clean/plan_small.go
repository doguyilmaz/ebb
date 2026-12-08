package clean

import (
	"context"
	"os"
	"path/filepath"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// Small files are aggregated in the tree. Obtain selected sizes once per
// containing directory, retaining only selected metadata. Fresh identity checks
// still decide whether execution is allowed; estimates never grant permission.
func (p *Planner) sizeSmallItems(ctx context.Context, items []Item) error {
	if p.Tree == nil {
		return nil
	}
	groups := map[string]map[string][]int{}
	for i, it := range items {
		if it.Blocked != "" || it.Action.Kind != "trash" || it.FindingID != "" || it.fileVersion == nil {
			continue
		}
		real := p.Links.Real(it.Path)
		if _, stored := p.Tree.Lookup(real); stored {
			continue
		}
		parent := filepath.Dir(real)
		id, known := p.Tree.Lookup(parent)
		if !known || p.Tree.Node(id).Kind != tree.KindDir {
			continue
		}
		if groups[parent] == nil {
			groups[parent] = map[string][]int{}
		}
		groups[parent][filepath.Base(real)] = append(groups[parent][filepath.Base(real)], i)
	}
	for parent, names := range groups {
		checked := map[int]bool{}
		rel, err := filepath.Rel(p.Tree.RootPath(), parent)
		if err != nil {
			continue
		}
		err = walk.VisitDirectory(ctx, p.Tree.RootPath(), rel, func(e walk.DirectoryEntry) error {
			for _, index := range names[e.Name] {
				it := &items[index]
				info, err := os.Lstat(p.Links.Real(it.Path))
				if e.Err != nil || e.Kind != tree.KindFile || e.Alloc >= 1<<20 || err != nil || !it.fileVersion.Matches(info) {
					continue
				}
				if e.Ino != it.Ino || e.Logical != uint64(info.Size()) || e.Modified != info.ModTime().Unix() {
					continue
				}
				it.Bytes = e.Reclaimable()
				checked[index] = true
			}
			return nil
		})
		if ctx.Err() != nil {
			return ctx.Err()
		}
		for _, indexes := range names {
			for _, i := range indexes {
				if err != nil || !checked[i] {
					items[i].Bytes = 0
					items[i].Warnings = append(items[i].Warnings, "The current reclaimable size could not be checked; this item is counted as 0 bytes.")
				}
			}
		}
	}
	return ctx.Err()
}
