package app

import (
	"context"
	"errors"
	"slices"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

var ErrReviewSyncScope = errors.New("macOS reports this scan location as synced. Scan it again to update protection, or choose a local folder to clean.")

func onlyKeptOrManual(items []clean.Item) bool {
	return !slices.ContainsFunc(items, func(item clean.Item) bool { return item.Blocked == "" && item.Action.Kind != "manual" })
}

func (a *App) verifyCleanupSource(ctx context.Context, source reviewScanSource, current *ScanResult, allowRecordedProtection bool) error {
	if err := source.verify(ctx, current); err != nil || source.path == "" {
		return err
	}
	if source.path == current.Tree.RootPath() && current.Tree.Node(current.Tree.Root()).Flags&tree.FlagSyncRoot != 0 {
		// Keep already-protected rows reviewable for their explanations, but
		// never run a previously prepared action against that source.
		if allowRecordedProtection {
			return nil
		}
		return ErrReviewSyncScope
	}
	observe := a.readReviewSyncScope
	if observe == nil {
		observe = walk.ObserveScanSyncScope
	}
	synced := observe(ctx, source.path)
	if err := ctx.Err(); err != nil {
		return err
	}
	if synced {
		return ErrReviewSyncScope
	}
	return nil
}
