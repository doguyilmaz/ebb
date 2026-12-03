package app

import (
	"context"
	"errors"
	"fmt"
	"path/filepath"

	"github.com/doguyilmaz/ebb/internal/walk"
)

// refreshRestoredPath re-lists the containing folder. Newly returned folders
// are walked by the native reader; ambiguous shared membership requires a fresh scan.
// This updates the working snapshot without inventing a full-scan history entry.
func (a *App) refreshRestoredPath(path string) error {
	last, err := a.Last()
	if err != nil {
		return nil
	} // An old receipt can still be restored without a saved scan.
	real := a.Links.Real(path)
	if !within(real, last.Tree.RootPath()) {
		return nil
	}
	ctx := context.Background()
	out, err := walk.Update(ctx, last.Tree.Copy(), []string{filepath.Dir(real)}, nil, walk.Options{Root: last.Tree.RootPath(), ExpectedRootIdentity: last.Meta.RootIdentity, Threads: a.Config().Scan.Threads})
	if err != nil {
		return fmt.Errorf("restored %s, but could not refresh its scan: %w", path, err)
	}
	updated := *last
	updated.Tree = out.Tree
	root := updated.Tree.Node(updated.Tree.Root())
	if updated.Tree.RootPath() == dataVolume || updated.Tree.RootPath() == "/" {
		updated.Volume.Attribute(root.Unique)
	} else {
		updated.Volume.Scanned = root.Unique
	}
	updated.Meta.Scanned, updated.Meta.Files = root.Alloc, uint64(root.Files)
	updated.Meta.Dirs = updated.Tree.DirectoryCount()
	findings, inspectionErrors := a.inspectFindings(ctx, updated.Tree, updated.Volume, a.Env.Now(), updated.Meta.RootIdentity)
	for _, err := range inspectionErrors {
		if errors.Is(err, errInspectionHomeChanged) {
			return fmt.Errorf("restored %s, but could not refresh its scan: %w", path, err)
		}
	}
	updated.Findings = findings
	saved, err := a.saveLast(&updated)
	if err != nil {
		return fmt.Errorf("restored %s, but could not save its updated scan: %w", path, err)
	}
	a.mu.Lock()
	a.cur, a.curFile, a.curGen = &updated, saved, a.curGen+1
	a.dropPackages()
	a.mu.Unlock()
	return nil
}
