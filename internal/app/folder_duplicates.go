package app

import (
	"context"
	"errors"
	"path/filepath"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/walk"
)

const folderSearchLifetime = 15 * time.Minute
const maxFolderSearchBytes = 128 << 20

var ErrNoFolderSearch = errors.New("folder search expired or is unavailable; search the folder again")
var ErrFolderSearchRequest = errors.New("folder search needs a new 32-character lowercase hexadecimal id and a plain absolute folder path")

type folderSearchEntry struct {
	state  api.FolderDuplicatesState
	result *dupes.FolderMatches
	stop   context.CancelFunc
	done   chan struct{}
	bytes  uint64
	expiry *time.Timer
}

func folderSearchPath(path string) bool {
	return filepath.IsAbs(path) && filepath.Clean(path) == path && len(path) <= 4096 && utf8.ValidString(path) && !strings.ContainsRune(path, 0)
}

// StartFolderDuplicatesContext admits work independently of last.json. Request
// cancellation applies to admission; once accepted, the ID owns the worker.
// Lifecycle callbacks must not synchronously wait for that worker to finish.
func (a *App) StartFolderDuplicatesContext(requestCtx context.Context, req api.FolderDuplicatesRequest, progress, done func(api.FolderDuplicatesState)) (api.FolderDuplicatesState, error) {
	if err := requestCtx.Err(); err != nil {
		return api.FolderDuplicatesState{}, err
	}
	if !validAppInspectionID(req.ID) || !folderSearchPath(req.Path) || req.ReferencePath != "" && (!folderSearchPath(req.ReferencePath) || !within(req.ReferencePath, req.Path)) {
		return api.FolderDuplicatesState{}, ErrFolderSearchRequest
	}
	if req.ReferenceStamp != nil {
		stamp := *req.ReferenceStamp
		if req.ReferencePath == "" || !stamp.Verifiable() || stamp.Size == 0 {
			return api.FolderDuplicatesState{}, ErrFolderSearchRequest
		}
		req.ReferenceStamp = &stamp
	}
	if err := dupes.CheckSearchFolder(req.Path); err != nil {
		return api.FolderDuplicatesState{}, err
	}
	a.mu.Lock()
	if err := requestCtx.Err(); err != nil {
		a.mu.Unlock()
		return api.FolderDuplicatesState{}, err
	}
	a.pruneFolderSearchesLocked()
	if a.folderSearches[req.ID] != nil || a.Env.Now().Before(a.cancelledFolderSearches[req.ID]) {
		a.mu.Unlock()
		return api.FolderDuplicatesState{}, ErrNoFolderSearch
	}
	if a.activeFolderSearch != "" {
		a.mu.Unlock()
		return api.FolderDuplicatesState{}, ErrWorkBusy
	}
	finish, err := a.reserveWorkLocked()
	if err != nil {
		a.mu.Unlock()
		return api.FolderDuplicatesState{}, err
	}
	ctx, cancel := context.WithCancel(context.Background())
	now := a.Env.Now()
	entry := &folderSearchEntry{state: api.FolderDuplicatesState{ID: req.ID, Path: req.Path, State: "running", Created: now}, stop: cancel, done: make(chan struct{})}
	if a.folderSearches == nil {
		a.folderSearches = map[string]*folderSearchEntry{}
	}
	a.folderSearches[req.ID], a.activeFolderSearch = entry, req.ID
	// Ready/wait is published after releasing the lease, but shutdown still
	// owns completion notifications and waits for them to return.
	a.operations.Add(1)
	initial := entry.snapshot()
	a.mu.Unlock()
	go func() {
		defer a.operations.Done()
		publish := func(discovery *api.Progress, content *dupes.Progress, inventory *dupes.FolderInventorySummary) {
			a.mu.Lock()
			if ctx.Err() != nil || entry.state.State != "running" {
				a.mu.Unlock()
				return
			}
			if discovery != nil {
				entry.state.Discovery = discovery
			}
			if content != nil {
				entry.state.Content = content
			}
			if inventory != nil {
				entry.state.Inventory = inventory
			}
			state := entry.snapshot()
			a.mu.Unlock()
			if progress != nil {
				progress(state)
			}
		}
		publish(&api.Progress{Phase: "discovering", Path: req.Path}, nil, nil)
		inventory, workErr := dupes.InspectFolderForReference(ctx, req.Path, req.ReferencePath, req.ReferenceStamp, func(p walk.Progress) {
			publish(&api.Progress{Phase: "discovering", Path: p.Path, Dirs: p.Dirs, Files: p.Files, Bytes: p.Bytes, Problems: p.Problems, ElapsedMs: p.Elapsed.Milliseconds()}, nil, nil)
		})
		var result *dupes.FolderMatches
		if workErr == nil {
			summary := inventory.Summary()
			publish(nil, &dupes.Progress{Phase: "sample"}, &summary)
			result, workErr = inventory.Find(ctx, req.MinSize, req.ReferencePath, func(p dupes.Progress) { publish(nil, &p, nil) })
		}
		finish()
		a.mu.Lock()
		// Cancellation may win after the last content read or while finish
		// releases the lease; check it under the same lock as cancellation.
		if ctx.Err() != nil {
			workErr = ctx.Err()
		} else if a.shutdown != nil {
			workErr = ErrShuttingDown
		}
		cancel()
		entry.stop = nil
		entry.state.Expires = a.Env.Now().Add(folderSearchLifetime)
		switch {
		case errors.Is(workErr, context.Canceled):
			entry.state.State = "cancelled"
		case workErr != nil:
			entry.state.State, entry.state.Error = "failed", workErr.Error()
			if errors.Is(workErr, walk.ErrInspectionMountRoot) {
				entry.state.ErrorCode = "folder-location-mounted-root"
				entry.state.Error = "Choose a folder inside this disk, or scan the disk in Storage and use the saved scan."
			}
			if req.ReferenceStamp != nil && errors.Is(workErr, dupes.ErrReferenceUnavailable) {
				entry.state.ErrorCode = "folder-reference-changed"
				entry.state.Error = "The compared file changed or is unavailable. Compare it again before searching for exact copies."
			}
		case result.RetainedBytes() > maxFolderSearchBytes:
			entry.state.State, entry.state.Error = "failed", "These matches are too large to retain. Choose a smaller folder."
		default:
			entry.result, entry.bytes, entry.state.State = result, result.RetainedBytes(), "ready"
			a.limitFolderSearchesLocked(entry)
			entry.expiry = time.AfterFunc(folderSearchLifetime, func() {
				a.mu.Lock()
				defer a.mu.Unlock()
				if a.folderSearches[req.ID] == entry {
					entry.retire("expired")
				}
			})
		}
		a.activeFolderSearch = ""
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
// worker's retained state. Large content reports are copied only on GET.
func (e *folderSearchEntry) snapshot() api.FolderDuplicatesState {
	s := e.state
	if s.Discovery != nil {
		p := *s.Discovery
		s.Discovery = &p
	}
	if s.Content != nil {
		p := *s.Content
		s.Content = &p
	}
	if s.Inventory != nil {
		p := *s.Inventory
		s.Inventory = &p
	}
	return s
}

func (e *folderSearchEntry) retire(state string) {
	if e.expiry != nil {
		e.expiry.Stop()
		e.expiry = nil
	}
	e.result, e.bytes, e.state.State = nil, 0, state
}

func (a *App) pruneFolderSearchesLocked() {
	now := a.Env.Now()
	for id, entry := range a.folderSearches {
		if entry.stop == nil && !now.Before(entry.state.Expires) {
			entry.retire("expired")
			delete(a.folderSearches, id)
		}
	}
	for id, expires := range a.cancelledFolderSearches {
		if !now.Before(expires) {
			delete(a.cancelledFolderSearches, id)
		}
	}
	for len(a.folderSearches) >= 8 {
		var oldest *folderSearchEntry
		for _, entry := range a.folderSearches {
			if entry.stop == nil && (oldest == nil || entry.state.Created.Before(oldest.state.Created)) {
				oldest = entry
			}
		}
		if oldest == nil {
			break
		}
		oldest.retire("expired")
		delete(a.folderSearches, oldest.state.ID)
	}
}

func (a *App) limitFolderSearchesLocked(keep *folderSearchEntry) {
	for {
		var count int
		var bytes uint64
		var oldest *folderSearchEntry
		for _, entry := range a.folderSearches {
			if entry.result != nil {
				count++
				bytes += entry.bytes
				if entry != keep && (oldest == nil || entry.state.Created.Before(oldest.state.Created)) {
					oldest = entry
				}
			}
		}
		if oldest == nil || count <= 3 && bytes <= 2*maxFolderSearchBytes {
			return
		}
		oldest.retire("expired")
	}
}

func (a *App) FolderDuplicates(ctx context.Context, id string, wait bool) (api.FolderDuplicatesState, error) {
	if err := ctx.Err(); err != nil {
		return api.FolderDuplicatesState{}, err
	}
	a.mu.Lock()
	entry := a.folderSearches[id]
	if entry == nil || entry.stop == nil && !a.Env.Now().Before(entry.state.Expires) || a.shutdown != nil {
		a.mu.Unlock()
		return api.FolderDuplicatesState{}, ErrNoFolderSearch
	}
	done := entry.done
	a.mu.Unlock()
	if wait {
		select {
		case <-done:
		case <-ctx.Done():
			return api.FolderDuplicatesState{}, ctx.Err()
		}
	}
	a.mu.Lock()
	if a.folderSearches[id] != entry || entry.stop == nil && !a.Env.Now().Before(entry.state.Expires) || a.shutdown != nil {
		a.mu.Unlock()
		return api.FolderDuplicatesState{}, ErrNoFolderSearch
	}
	state, result := entry.snapshot(), entry.result
	a.mu.Unlock()
	if result != nil {
		report := result.Snapshot()
		state.Result = &report
	}
	return state, nil
}

func (a *App) CancelFolderDuplicates(ctx context.Context, id string) (api.FolderDuplicatesState, error) {
	if !validAppInspectionID(id) {
		return api.FolderDuplicatesState{}, ErrNoFolderSearch
	}
	a.mu.Lock()
	if a.shutdown != nil {
		a.mu.Unlock()
		return api.FolderDuplicatesState{}, ErrShuttingDown
	}
	a.pruneFolderSearchesLocked()
	if a.cancelledFolderSearches == nil {
		a.cancelledFolderSearches = map[string]time.Time{}
	}
	if len(a.cancelledFolderSearches) >= 64 {
		var oldest string
		for key, expires := range a.cancelledFolderSearches {
			if oldest == "" || expires.Before(a.cancelledFolderSearches[oldest]) {
				oldest = key
			}
		}
		delete(a.cancelledFolderSearches, oldest)
	}
	now := a.Env.Now()
	a.cancelledFolderSearches[id] = now.Add(folderSearchLifetime)
	entry := a.folderSearches[id]
	if entry == nil {
		a.mu.Unlock()
		return api.FolderDuplicatesState{ID: id, State: "cancelled", Created: now, Expires: now.Add(folderSearchLifetime)}, nil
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
		return api.FolderDuplicatesState{}, ctx.Err()
	}
	return a.FolderDuplicates(ctx, id, false)
}
