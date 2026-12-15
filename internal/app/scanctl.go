package app

import (
	"context"
	"errors"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func (a *App) begin(root string) (func(), error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	switch {
	case a.shutdown != nil:
		return nil, ErrShuttingDown
	case a.running:
		return nil, ErrScanRunning
	case a.cleaning:
		return nil, ErrCleaning
	case a.dupes.running:
		return nil, ErrSearching
	}
	finish, err := a.reserveWorkLocked()
	if err != nil {
		return nil, err
	}
	a.running, a.scanRoot, a.scanErr, a.progress = true, root, nil, nil
	a.stoppedSave = nil
	return finish, nil
}

func (a *App) end(err error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	a.running, a.stop, a.scanErr = false, nil, err
	if errors.Is(err, ErrScanStopped) {
		a.stoppedSave = fileNow(a.statePath("last.json"))
	}
}

// StopScan cancels the background scan, if one runs; the last result stays.
func (a *App) StopScan() bool {
	a.mu.Lock()
	defer a.mu.Unlock()
	if !a.running || a.stop == nil {
		return false
	}
	a.stop()
	return true
}

// A full walk counts both files and folders. Reuse a matching inventory
// without loading a saved tree just to estimate progress.
func (a *App) estimatedScanItems(root, identity string) uint64 {
	display := a.Links.Display(root)
	a.mu.Lock()
	var total uint64
	if cur := a.cur; cur != nil && cur.Meta.Root == display && cur.Meta.RootIdentity == identity &&
		cur.Meta.ReadCoverage == nil && !cur.Meta.Incremental {
		if n := cur.Meta.Files + cur.Meta.Dirs; n > cur.Meta.Files && n > 1 {
			total = n
		}
	}
	a.mu.Unlock()
	if total != 0 {
		return total
	}
	return volume.EstimatedItems(root)
}

// StartScan runs a scan in the background. progress is called every 100 ms
// and done once at the end.
func (a *App) StartScan(opt ScanOptions, progress func(api.Progress), done func(*ScanResult, error)) error {
	root := opt.Root
	if root == "" {
		root = a.DefaultRoot()
	}
	finish, err := a.begin(a.Links.Display(root))
	if err != nil {
		return err
	}
	ctx, cancel := context.WithCancel(context.Background())
	a.mu.Lock()
	a.stop = cancel
	if a.shutdown != nil {
		cancel()
	}
	a.mu.Unlock()
	go func() {
		defer finish()
		defer cancel()
		var estimatedItems uint64
		res, err := a.scan(ctx, opt, func(p walk.Progress) {
			// Incremental walks only enumerate changed folders. They enter
			// reading-files only if a full rescan becomes necessary.
			if p.Phase == "reading-files" {
				estimatedItems = a.estimatedScanItems(p.Path, opt.ExpectedRootIdentity)
			}
			ap := api.Progress{EstimatedItems: estimatedItems, Phase: p.Phase, Dirs: p.Dirs, Files: p.Files, Bytes: p.Bytes, Problems: p.Problems, Path: a.Links.Display(p.Path), ElapsedMs: p.Elapsed.Milliseconds()}
			a.mu.Lock()
			a.progress = &ap
			a.mu.Unlock()
			if progress != nil {
				progress(ap)
			}
		})
		if errors.Is(err, context.Canceled) {
			err = ErrScanStopped
		}
		a.end(err)
		if done != nil {
			done(res, err)
		}
	}()
	return nil
}

func (a *App) ScanState() api.ScanState {
	a.mu.Lock()
	defer a.mu.Unlock()
	return a.scanStateLocked()
}

func (a *App) scanStateLocked() api.ScanState {
	state := api.ScanState{Running: a.running, Root: a.scanRoot, Progress: a.progress}
	if errors.Is(a.scanErr, ErrScanStopped) {
		state.Stopped = true
		return state
	}
	if a.scanErr != nil {
		state.Error = a.scanErr.Error()
		switch {
		case errors.Is(a.scanErr, walk.ErrScanRootDataless):
			state.ErrorCode = "scan-location-online-only"
		case errors.Is(a.scanErr, walk.ErrScanRootNoVolumeID):
			state.ErrorCode = "scan-location-identity-unavailable"
		case errors.Is(a.scanErr, walk.ErrScanRootAccessDenied):
			state.ErrorCode = "scan-location-access-denied"
		case errors.Is(a.scanErr, walk.ErrScanRootChanged):
			state.ErrorCode = "scan-location-changed"
		}
	}
	return state
}

// Elapsed since the last scan finished, for staleness checks.
func (a *App) LastAge() time.Duration {
	r, err := a.Last()
	if err != nil {
		return -1
	}
	return a.Env.Now().Sub(r.Meta.Time)
}
