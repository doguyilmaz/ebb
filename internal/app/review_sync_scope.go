package app

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

var ErrReviewSyncScope = errors.New("macOS reports a synced location in this review. Scan again to update protection, or choose a local folder to clean.")
var ErrReviewDirectoryChanged = errors.New("A folder in this review could not be verified. Scan it again before reviewing the whole folder.")
var ErrReviewOnlineOnly = errors.New("macOS reports an online-only item in this review. ebb kept it in place.")

var ErrReviewCloudRegistration = errors.New("cloud location protection changed")

var ErrReviewItemUnavailable = errors.New("Cannot verify the reviewed item")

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
	synced := a.observeReviewSyncScope(ctx, source.path)
	if err := ctx.Err(); err != nil {
		return err
	}
	if synced {
		return ErrReviewSyncScope
	}
	return nil
}

func (a *App) observeReviewSyncScope(ctx context.Context, path string) bool {
	if a.readReviewSyncScope != nil {
		return a.readReviewSyncScope(ctx, path)
	}
	return walk.ObserveScanSyncScope(ctx, path)
}

func (a *App) verifyCleanupTargets(ctx context.Context, source reviewScanSource, items []clean.Item) error {
	cloud := clean.KnownCloudLocations(a.Env.Home())
	checked := make(map[string]struct{})
	for _, item := range items {
		if err := a.verifyTargetWithCloud(ctx, source, item, checked, cloud); err != nil {
			return err
		}
	}
	return ctx.Err()
}

func (a *App) verifyCleanupTarget(ctx context.Context, source reviewScanSource, item clean.Item, checked map[string]struct{}) error {
	return a.verifyTargetWithCloud(ctx, source, item, checked, clean.KnownCloudLocations(a.Env.Home()))
}

func (a *App) verifyTargetWithCloud(ctx context.Context, source reviewScanSource, item clean.Item, checked map[string]struct{}, cloud clean.CloudLocations) error {
	if err := ctx.Err(); err != nil || item.Blocked != "" || item.Action.Kind == "manual" {
		return err
	}
	real := a.Links.Real(item.Path)
	location := filepath.Dir(real)
	// A directory can be a sync root itself. For a file or a leaf link,
	// cleanup changes an entry in the containing directory's namespace.
	info, err := os.Lstat(real)
	if err != nil {
		return fmt.Errorf("%w: %s (%s)", ErrReviewItemUnavailable, clean.LocationReadReason(err), item.Path)
	}
	if err := cloud.CheckReviewPath(item.Path, real); err != nil {
		var accessError *os.PathError
		if errors.As(err, &accessError) {
			return fmt.Errorf("%w: %s (%s)", ErrReviewItemUnavailable, clean.LocationReadReason(err), item.Path)
		}
		return fmt.Errorf("%w: %v (%s)", ErrReviewCloudRegistration, err, item.Path)
	}
	if walk.IsOnlineOnly(info) {
		return fmt.Errorf("%w (%s)", ErrReviewOnlineOnly, item.Path)
	}
	isDirectory := info.IsDir()
	if isDirectory {
		location = real
	}
	if _, found := checked[location]; !found && location != source.path {
		synced := a.observeReviewSyncScope(ctx, location)
		if err := ctx.Err(); err != nil {
			return err
		}
		if synced {
			return fmt.Errorf("%w (%s)", ErrReviewSyncScope, a.Links.Display(location))
		}
		if checked != nil {
			checked[location] = struct{}{}
		}
	}
	if !isDirectory || (item.Action.Kind != "trash" && item.Action.Kind != "delete") {
		return ctx.Err()
	}
	check := a.readReviewDirectory
	if check == nil {
		check = walk.CheckCleanupDirectory
	}
	err = check(ctx, real, uint64(item.Dev), item.Ino)
	switch {
	case err == nil, errors.Is(err, context.Canceled), errors.Is(err, context.DeadlineExceeded):
		return err
	case errors.Is(err, walk.ErrCleanupDirectorySynced):
		var child *os.PathError
		if errors.As(err, &child) {
			location = child.Path
		}
		return fmt.Errorf("%w (%s)", ErrReviewSyncScope, a.Links.Display(location))
	default:
		return fmt.Errorf("%w (%s)", ErrReviewDirectoryChanged, a.Links.Display(location))
	}
}
