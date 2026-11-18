package app

import (
	"context"
	"errors"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/walk"
)

const imageCatalogLifetime = 15 * time.Minute
const maxImageCatalogBytes = 64 << 20

var ErrNoImageCatalog = errors.New("image catalog expired or is unavailable; search the folder again")
var ErrImageCatalogRequest = errors.New("image catalog needs a new 32-character lowercase hexadecimal id and a plain absolute folder path")

type imageCatalogEntry struct {
	state  api.ImageCatalogState
	result *dupes.ImageCandidates
	stop   context.CancelFunc
	done   chan struct{}
	bytes  uint64
	expiry *time.Timer
}

// StartImageCatalogContext admits work independently of last.json. Request
// cancellation applies to admission; once accepted, the ID owns the worker.
// Lifecycle callbacks must not synchronously wait for that worker to finish.
func (a *App) StartImageCatalogContext(requestCtx context.Context, req api.ImageCatalogRequest, progress, done func(api.ImageCatalogState)) (api.ImageCatalogState, error) {
	if err := requestCtx.Err(); err != nil {
		return api.ImageCatalogState{}, err
	}
	if !validAppInspectionID(req.ID) || !folderSearchPath(req.Path) || (req.Kind != "" && req.Kind != "pdf") {
		return api.ImageCatalogState{}, ErrImageCatalogRequest
	}
	if err := dupes.CheckSearchFolder(req.Path); err != nil {
		return api.ImageCatalogState{}, err
	}
	a.mu.Lock()
	if err := requestCtx.Err(); err != nil {
		a.mu.Unlock()
		return api.ImageCatalogState{}, err
	}
	a.pruneImageCatalogsLocked()
	if a.imageCatalogs[req.ID] != nil || a.Env.Now().Before(a.cancelledImageCatalogs[req.ID]) {
		a.mu.Unlock()
		return api.ImageCatalogState{}, ErrNoImageCatalog
	}
	if a.activeImageCatalog != "" {
		a.mu.Unlock()
		return api.ImageCatalogState{}, ErrWorkBusy
	}
	finish, err := a.reserveWorkLocked()
	if err != nil {
		a.mu.Unlock()
		return api.ImageCatalogState{}, err
	}
	ctx, cancel := context.WithCancel(context.Background())
	now := a.Env.Now()
	entry := &imageCatalogEntry{state: api.ImageCatalogState{ID: req.ID, Path: req.Path, Kind: req.Kind, State: "running", Created: now}, stop: cancel, done: make(chan struct{})}
	if a.imageCatalogs == nil {
		a.imageCatalogs = map[string]*imageCatalogEntry{}
	}
	a.imageCatalogs[req.ID], a.activeImageCatalog = entry, req.ID
	// Ready/wait is published after releasing the lease, but shutdown still
	// owns completion notifications and waits for them to return.
	a.operations.Add(1)
	initial := entry.snapshot()
	a.mu.Unlock()
	go func() {
		defer a.operations.Done()
		publish := func(p walk.Progress) {
			a.mu.Lock()
			if ctx.Err() != nil || entry.state.State != "running" {
				a.mu.Unlock()
				return
			}
			phase := p.Phase
			if phase != "checking-images" && phase != "checking-pdfs" {
				phase = "discovering"
			}
			entry.state.Discovery = &api.Progress{Phase: phase, Path: p.Path, Dirs: p.Dirs, Files: p.Files, Bytes: p.Bytes, Problems: p.Problems, ElapsedMs: p.Elapsed.Milliseconds()}
			snapshot := entry.snapshot()
			a.mu.Unlock()
			if progress != nil {
				progress(snapshot)
			}
		}
		publish(walk.Progress{Path: req.Path, Phase: "discovering"})
		inspect := dupes.InspectImageCandidates
		if req.Kind == "pdf" {
			inspect = dupes.InspectPDFCandidates
		}
		result, workErr := inspect(ctx, req.Path, publish)
		finish()
		a.mu.Lock()
		// Cancellation may win after the last metadata observation or while finish
		// releases the lease; check it under the same lock as cancellation.
		if ctx.Err() != nil {
			workErr = ctx.Err()
		} else if a.shutdown != nil {
			workErr = ErrShuttingDown
		}
		cancel()
		entry.stop = nil
		entry.state.Expires = a.Env.Now().Add(imageCatalogLifetime)
		switch {
		case errors.Is(workErr, context.Canceled):
			entry.state.State = "cancelled"
		case workErr != nil:
			entry.state.State, entry.state.Error = "failed", workErr.Error()
		case result.RetainedBytes() > maxImageCatalogBytes:
			entry.state.State, entry.state.Error = "failed", "This image catalog is too large to retain. Choose a smaller folder."
		default:
			entry.result, entry.bytes, entry.state.State = result, result.RetainedBytes(), "ready"
			summary := result.Summary()
			entry.state.Summary = &summary
			a.limitImageCatalogsLocked(entry)
			entry.expiry = time.AfterFunc(imageCatalogLifetime, func() {
				a.mu.Lock()
				defer a.mu.Unlock()
				if a.imageCatalogs[req.ID] == entry {
					entry.retire("expired")
				}
			})
		}
		a.activeImageCatalog = ""
		close(entry.done)
		state := entry.snapshot()
		a.mu.Unlock()
		if done != nil {
			done(state)
		}
	}()
	return initial, nil
}

// snapshot clones progress pointers too: caller-owned UI data never aliases a
// worker's retained state. Catalog pages are copied only by the paginated entries endpoint.
func (e *imageCatalogEntry) snapshot() api.ImageCatalogState {
	s := e.state
	if s.Discovery != nil {
		p := *s.Discovery
		s.Discovery = &p
	}
	if s.Summary != nil {
		summary := *s.Summary
		s.Summary = &summary
	}
	return s
}

func (e *imageCatalogEntry) retire(state string) {
	if e.expiry != nil {
		e.expiry.Stop()
		e.expiry = nil
	}
	e.result, e.bytes, e.state.State, e.state.Summary = nil, 0, state, nil
}

func (a *App) pruneImageCatalogsLocked() {
	now := a.Env.Now()
	for id, entry := range a.imageCatalogs {
		if entry.stop == nil && !now.Before(entry.state.Expires) {
			entry.retire("expired")
			delete(a.imageCatalogs, id)
		}
	}
	for id, expires := range a.cancelledImageCatalogs {
		if !now.Before(expires) {
			delete(a.cancelledImageCatalogs, id)
		}
	}
	for len(a.imageCatalogs) >= 8 {
		var oldest *imageCatalogEntry
		for _, entry := range a.imageCatalogs {
			if entry.stop == nil && (oldest == nil || entry.state.Created.Before(oldest.state.Created)) {
				oldest = entry
			}
		}
		if oldest == nil {
			break
		}
		oldest.retire("expired")
		delete(a.imageCatalogs, oldest.state.ID)
	}
}

func (a *App) limitImageCatalogsLocked(keep *imageCatalogEntry) {
	for {
		var count int
		var bytes uint64
		var oldest *imageCatalogEntry
		for _, entry := range a.imageCatalogs {
			if entry.result != nil {
				count++
				bytes += entry.bytes
				if entry != keep && (oldest == nil || entry.state.Created.Before(oldest.state.Created)) {
					oldest = entry
				}
			}
		}
		if oldest == nil || count <= 3 && bytes <= 2*maxImageCatalogBytes {
			return
		}
		oldest.retire("expired")
	}
}

func (a *App) ImageCatalog(ctx context.Context, id string, wait bool) (api.ImageCatalogState, error) {
	if err := ctx.Err(); err != nil {
		return api.ImageCatalogState{}, err
	}
	a.mu.Lock()
	entry := a.imageCatalogs[id]
	if entry == nil || entry.stop == nil && !a.Env.Now().Before(entry.state.Expires) || a.shutdown != nil {
		a.mu.Unlock()
		return api.ImageCatalogState{}, ErrNoImageCatalog
	}
	done := entry.done
	a.mu.Unlock()
	if wait {
		select {
		case <-done:
		case <-ctx.Done():
			return api.ImageCatalogState{}, ctx.Err()
		}
	}
	a.mu.Lock()
	if a.imageCatalogs[id] != entry || entry.stop == nil && !a.Env.Now().Before(entry.state.Expires) || a.shutdown != nil {
		a.mu.Unlock()
		return api.ImageCatalogState{}, ErrNoImageCatalog
	}
	state := entry.snapshot()
	a.mu.Unlock()
	return state, nil
}

func (a *App) CancelImageCatalog(ctx context.Context, id string) (api.ImageCatalogState, error) {
	if !validAppInspectionID(id) {
		return api.ImageCatalogState{}, ErrNoImageCatalog
	}
	a.mu.Lock()
	if a.shutdown != nil {
		a.mu.Unlock()
		return api.ImageCatalogState{}, ErrShuttingDown
	}
	a.pruneImageCatalogsLocked()
	if a.cancelledImageCatalogs == nil {
		a.cancelledImageCatalogs = map[string]time.Time{}
	}
	if len(a.cancelledImageCatalogs) >= 64 {
		var oldest string
		for key, expires := range a.cancelledImageCatalogs {
			if oldest == "" || expires.Before(a.cancelledImageCatalogs[oldest]) {
				oldest = key
			}
		}
		delete(a.cancelledImageCatalogs, oldest)
	}
	now := a.Env.Now()
	a.cancelledImageCatalogs[id] = now.Add(imageCatalogLifetime)
	entry := a.imageCatalogs[id]
	if entry == nil {
		a.mu.Unlock()
		return api.ImageCatalogState{ID: id, State: "cancelled", Created: now, Expires: now.Add(imageCatalogLifetime)}, nil
	}
	if entry.stop != nil {
		entry.state.State = "cancelling"
		entry.stop()
	} else {
		entry.retire("cancelled")
	}
	done := entry.done
	a.mu.Unlock()
	select {
	case <-done:
	case <-ctx.Done():
		return api.ImageCatalogState{}, ctx.Err()
	}
	return a.ImageCatalog(ctx, id, false)
}
