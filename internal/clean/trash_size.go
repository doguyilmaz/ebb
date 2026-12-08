package clean

import (
	"context"
	"io/fs"
	"os"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// A partially protected Trash cannot use the finding's whole-folder estimate.
// Use the recorded reclaimable sizes of selected folders. Read only top-level
// metadata for loose files, which the scan may have aggregated into their parent.
func (p *Planner) reviewedTrashSize(ctx context.Context, path string, expected fs.FileInfo, entries []TrashReviewEntry) (uint64, bool) {
	folders, files := make(map[string]bool), make(map[string]bool)
	for _, e := range entries {
		if e.KeptReason != "" {
			continue
		}
		if e.Folder {
			folders[e.Name] = true
		} else {
			files[e.Name] = true
		}
	}
	var size uint64
	if len(folders) > 0 {
		if p.Tree == nil {
			return 0, false
		}
		root, ok := p.Tree.Lookup(path)
		if !ok {
			return 0, false
		}
		for _, id := range p.Tree.Children(root) {
			if ctx.Err() != nil {
				return 0, false
			}
			n := p.Tree.Node(id)
			if folders[n.Name] && n.Kind == tree.KindDir {
				size += p.Tree.Reclaimable(id)
				delete(folders, n.Name)
			}
		}
		if len(folders) > 0 {
			return 0, false
		}
	}
	if len(files) > 0 {
		err := walk.VisitDirectory(ctx, path, ".", func(e walk.DirectoryEntry) error {
			if files[e.Name] && e.Err == nil && e.Kind != tree.KindDir {
				size += e.Reclaimable()
				delete(files, e.Name)
			}
			return nil
		})
		if err != nil || len(files) > 0 {
			return 0, false
		}
	}
	current, err := os.Lstat(path)
	if err != nil || !sameTrashVersion(current, expected) {
		return 0, false
	}
	return size, true
}
