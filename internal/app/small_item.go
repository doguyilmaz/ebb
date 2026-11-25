package app

import (
	"context"
	"errors"
	"path/filepath"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// smallItem resolves a file omitted from the compact tree, within a known
// scanned parent. The descriptor-based visitor never follows a file symlink.
func (a *App) smallItem(ctx context.Context, path string, protection browseProtection) (*ScanResult, api.Item, error) {
	path = filepath.Clean(path)
	r, parent, err := a.Resolve(filepath.Dir(path))
	if err != nil {
		return nil, api.Item{}, err
	}
	if r.Tree.Node(parent).Kind != tree.KindDir {
		return nil, api.Item{}, ErrNotInScan
	}
	real, err := a.scannedPath(r.Tree.RootPath(), path)
	if err != nil {
		return nil, api.Item{}, err
	}
	if filepath.Dir(real) != r.Tree.Path(parent) {
		return nil, api.Item{}, ErrNotInScan
	}
	rel, err := filepath.Rel(r.Tree.RootPath(), r.Tree.Path(parent))
	if err != nil {
		return nil, api.Item{}, err
	}
	var item api.Item
	found := errors.New("small file found")
	err = r.visitDirectory(ctx, rel, func(e walk.DirectoryEntry) error {
		if e.Name != filepath.Base(real) || e.Err != nil || e.Kind != tree.KindFile || e.Alloc >= 1<<20 {
			return nil
		}
		item = api.Item{Path: a.Links.Display(real), Name: e.Name, Kind: "file", Alloc: e.Alloc, Bytes: e.Reclaimable(), Files: 1, Modified: e.Modified}
		return found
	})
	if errors.Is(err, found) {
		return r, protection.item(item, r.Tree, parent), nil
	}
	if err != nil {
		return nil, api.Item{}, err
	}
	return nil, api.Item{}, ErrNotInScan
}
