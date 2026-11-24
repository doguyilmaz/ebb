package app

import (
	"context"
	"errors"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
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
	return finish, nil
}

func (a *App) end(err error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	a.running, a.stop = false, nil
	if err != nil && !errors.Is(err, ErrScanStopped) {
		a.scanErr = err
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

// StartScan runs a scan in the background. progress is called every 100 ms
// and done once at the end.
func (a *App) StartScan(opt ScanOptions, progress func(api.Progress), done func(*ScanResult, error)) error {
	if opt.ExpectedRootIdentity != "" {
		opt.Full = true
	}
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
		if !opt.Full && ctx.Err() == nil {
			if _, err := a.refreshWorkSnapshot(); err != nil {
				opt.Full = true
			}
		}
		res, err := a.scan(ctx, opt, func(p walk.Progress) {
			ap := api.Progress{Phase: p.Phase, Dirs: p.Dirs, Files: p.Files, Bytes: p.Bytes, Problems: p.Problems, Path: a.Links.Display(p.Path), ElapsedMs: p.Elapsed.Milliseconds()}
			a.mu.Lock()
			a.progress = &ap
			a.mu.Unlock()
			if progress != nil {
				progress(ap)
			}
		})
		if ctx.Err() != nil {
			res, err = nil, ErrScanStopped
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
	state := api.ScanState{Running: a.running, Root: a.scanRoot, Progress: a.progress}
	if a.scanErr != nil {
		state.Error = a.scanErr.Error()
		if errors.Is(a.scanErr, walk.ErrScanRootChanged) {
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
