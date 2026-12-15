package app

import (
	"context"

	"github.com/doguyilmaz/ebb/internal/tree"
)

type liveWalk struct {
	ctx  context.Context
	tree *tree.Tree
}

type ScanPreview struct {
	Epoch  uint64              `json:"epoch"`
	Folder *tree.FolderPreview `json:"folder,omitempty"`
}

// Only a full walk builds a new tree in isolation. A refresh can reuse
// nodes from the last saved scan, so it never exposes its working copy.
func (a *App) ScanPreview(ctx context.Context, epoch uint64, id tree.ID, filter string) ScanPreview {
	a.mu.Lock()
	walk, current := a.liveWalk, a.workEpoch
	a.mu.Unlock()
	if walk == nil || walk.ctx.Err() != nil || ctx.Err() != nil {
		return ScanPreview{}
	}
	if epoch != current && (epoch != 0 || id != 0) {
		return ScanPreview{Epoch: current}
	}
	folder := walk.tree.Preview(ctx, id, filter)
	a.mu.Lock()
	defer a.mu.Unlock()
	if walk != a.liveWalk || walk.ctx.Err() != nil || ctx.Err() != nil {
		return ScanPreview{}
	}
	return ScanPreview{Epoch: current, Folder: folder}
}
