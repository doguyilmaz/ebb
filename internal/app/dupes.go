package app

import (
	"context"
	"errors"
	"runtime"
	"slices"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

var ErrSearching = errors.New("a duplicate search is running: try again when it is done")

// dupesRoot is where a search looks when no folder is given: the person's own files.
// dupesRoot is the folder to search: the one asked for, else home, else (when
// the last scan was of another disk or a folder outside home) that scan's root.
func (a *App) dupesRoot(path string) string {
	if path != "" {
		return path
	}
	home := a.Env.Home()
	if r, err := a.Last(); err == nil && !within(a.Links.Real(home), a.Links.Real(r.Meta.Root)) {
		return r.Meta.Root
	}
	return home
}

// FindDuplicates searches below path (empty: home) and waits for the result.
func (a *App) FindDuplicates(ctx context.Context, path string, minSize uint64, progress func(dupes.Progress)) (*dupes.Result, error) {
	finish, err := a.beginSearch()
	if err != nil {
		return nil, err
	}
	defer finish()
	if _, err := a.refreshWorkSnapshot(); err != nil {
		a.endSearch(nil, nil)
		return nil, err
	}
	r, id, err := a.Resolve(a.dupesRoot(path))
	if err != nil {
		a.endSearch(nil, nil)
		return nil, err
	}
	res, err := a.findDuplicates(ctx, r, id, minSize, tree.None, progress)
	a.endSearch(res, err)
	return res, err
}

// StartDuplicates searches in the background; done gets the result.
func (a *App) StartDuplicates(path string, minSize uint64, progress func(dupes.Progress), done func(*dupes.Result, error)) error {
	return a.startDuplicates(path, minSize, "", progress, done)
}

func (a *App) StartDuplicatesForFile(path, reference string, progress func(dupes.Progress), done func(*dupes.Result, error)) error {
	if reference == "" {
		return dupes.ErrReferenceUnavailable
	}
	return a.startDuplicates(path, 0, reference, progress, done)
}

func (a *App) startDuplicates(path string, minSize uint64, reference string, progress func(dupes.Progress), done func(*dupes.Result, error)) error {
	finish, err := a.beginSearch()
	if err != nil {
		return err
	}
	if _, err := a.refreshWorkSnapshot(); err != nil {
		a.endSearch(nil, nil)
		finish()
		return err
	}
	// Resolved once the search holds its turn, so no scan moves the tree in between.
	r, id, err := a.Resolve(a.dupesRoot(path))
	if err == nil {
		err = dupes.ValidateScope(r.Tree, id)
	}
	if err == nil {
		err = walk.VerifyScanRootIdentity(context.Background(), r.Tree.RootPath(), r.Meta.RootIdentity)
	}
	if err != nil {
		a.endSearch(nil, nil)
		finish()
		return err
	}
	referenceID := tree.None
	if reference != "" {
		selected, found, err := a.Resolve(reference)
		if err == nil && (selected.Tree != r.Tree || r.Tree.Node(id).Kind != tree.KindDir || selected.Tree.Node(found).Kind != tree.KindFile || !within(selected.Tree.Path(found), r.Tree.Path(id))) {
			err = dupes.ErrReferenceUnavailable
		}
		if err != nil {
			a.endSearch(nil, nil)
			finish()
			return err
		}
		referenceID = found
	}
	ctx, cancel := context.WithCancel(context.Background())
	a.mu.Lock()
	a.dupes.stop = cancel
	if a.shutdown != nil {
		cancel()
	}
	a.mu.Unlock()
	go func() {
		defer finish()
		res, err := a.findDuplicates(ctx, r, id, minSize, referenceID, func(p dupes.Progress) {
			a.mu.Lock()
			a.dupes.progress = &p
			a.mu.Unlock()
			if progress != nil {
				progress(p)
			}
		})
		cancel()
		a.endSearch(res, err)
		if done != nil {
			done(res, err)
		}
	}()
	return nil
}

func (a *App) findDuplicates(ctx context.Context, r *ScanResult, id tree.ID, minSize uint64, reference tree.ID, progress func(dupes.Progress)) (*dupes.Result, error) {
	var res dupes.Result
	var err error
	var proof walk.InspectionLocation
	if reference != tree.None {
		if err := dupes.PrepareContentReads(); err != nil {
			return nil, err
		}
		if runtime.GOOS == "darwin" {
			proof, err = walk.ReadInspectionLocation(ctx, r.Tree.Path(reference))
			if err != nil {
				return nil, err
			}
		}
	}
	identity := r.Meta.RootIdentity
	if identity != "" {
		res, err = dupes.FindBound(ctx, r.Tree, a.Links, id, max(minSize, 1<<20), reference, identity, progress)
	} else if reference != tree.None {
		res, err = dupes.FindReference(ctx, r.Tree, a.Links, id, reference, progress)
	} else {
		res, err = dupes.Find(ctx, r.Tree, a.Links, id, max(minSize, 1<<20), progress)
	}
	if err == nil && reference != tree.None && runtime.GOOS == "darwin" {
		err = proof.Revalidate(ctx)
	}
	if err != nil {
		return nil, err
	}
	if err := state.SaveJSON(a.statePath("duplicates.json"), res); err != nil {
		return nil, err
	}
	return &res, nil
}

// beginSearch: a search reads the tree that scans and cleanups edit, so one
// thing runs at a time.
func (a *App) beginSearch() (func(), error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	switch {
	case a.shutdown != nil:
		return nil, ErrShuttingDown
	case a.dupes.running:
		return nil, ErrSearching
	case a.running:
		return nil, ErrScanRunning
	case a.cleaning:
		return nil, ErrCleaning
	}
	finish, err := a.reserveWorkLocked()
	if err != nil {
		return nil, err
	}
	a.dupes.running, a.dupes.progress, a.dupes.err, a.dupes.stopped = true, nil, "", false
	return finish, nil
}

func (a *App) endSearch(res *dupes.Result, err error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	a.dupes.running, a.dupes.stop = false, nil
	if res != nil {
		// findDuplicates saved it: not news to this process.
		a.dupes.last, a.dupes.file = res, fileNow(a.statePath("duplicates.json"))
	}
	switch {
	case errors.Is(err, context.Canceled):
		a.dupes.stopped = true
	case err != nil:
		a.dupes.err = err.Error()
	}
}

// StopDuplicates cancels the background search, if one runs.
func (a *App) StopDuplicates() bool {
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.dupes.stop == nil {
		return false
	}
	a.dupes.stop()
	return true
}

// Duplicates is the search as the window shows it: running or not, and the
// last result (also from before a restart).
func (a *App) Duplicates() api.DuplicatesState {
	a.mu.Lock()
	a.dupes.observed = true
	last, reloaded := a.lastDupes()
	state := api.DuplicatesState{Running: a.dupes.running, Stopped: a.dupes.stopped, Progress: a.dupes.progress, Result: last, Error: a.dupes.err}
	notify := a.externalDupesReload
	a.mu.Unlock()
	if reloaded && notify != nil {
		notify()
	}
	return state
}

// DuplicateActivity is cheap startup metadata. It neither reads the saved
// result nor subscribes the caller to external result reloads.
func (a *App) DuplicateActivity() api.DuplicatesState {
	a.mu.Lock()
	defer a.mu.Unlock()
	return api.DuplicatesState{Running: a.dupes.running, Stopped: a.dupes.stopped, Progress: a.dupes.progress, Error: a.dupes.err}
}

// RefreshExternalDuplicates checks for a duplicate result saved by another
// process, but only after this app has requested duplicate state once. The
// server's regular status poll can then refresh an open duplicates page
// without loading duplicates.json for every user who never opens that page.
func (a *App) RefreshExternalDuplicates() {
	a.mu.Lock()
	observed := a.dupes.observed
	a.mu.Unlock()
	if observed {
		_ = a.Duplicates()
	}
}

// lastDupes is the last search: the one in memory, or the one in
// duplicates.json when that is another save, from before a restart or from a
// search or cleanup in a terminal. Not while a search runs here, which saves
// a newer one. The caller holds a.mu.
func (a *App) lastDupes() (*dupes.Result, bool) {
	path := a.statePath("duplicates.json")
	fi := fileNow(path)
	if fi == nil || a.dupes.running || sameSave(fi, a.dupes.file) {
		return a.dupes.last, false
	}
	known := a.dupes.observed
	// Once per save, so a file that cannot be read is not read on every request.
	a.dupes.file = fi
	var res dupes.Result
	if state.LoadJSON(path, &res) == nil {
		a.dupes.last = &res
		return a.dupes.last, known
	}
	return a.dupes.last, false
}

// forgetCopies drops copies a cleanup removed, and groups left with one.
// The search may be one from before a restart that nobody looked at since.
func (a *App) forgetCopies(gone []string) {
	a.mu.Lock()
	defer a.mu.Unlock()
	last, _ := a.lastDupes()
	if len(gone) == 0 || last == nil {
		return
	}
	res := *last
	res.Groups, res.Wasted = nil, 0
	for _, g := range a.dupes.last.Groups {
		g.Copies = slices.DeleteFunc(slices.Clone(g.Copies), func(c dupes.Copy) bool {
			return slices.ContainsFunc(gone, func(p string) bool { return within(c.Path, p) })
		})
		if len(g.Copies) < 2 {
			continue
		}
		g.Wasted = 0
		for _, c := range g.Copies[1:] {
			g.Wasted += c.Bytes
		}
		res.Groups = append(res.Groups, g)
		res.Wasted += g.Wasted
	}
	a.dupes.last = &res
	if state.SaveJSON(a.statePath("duplicates.json"), res) == nil {
		a.dupes.file = fileNow(a.statePath("duplicates.json"))
	}
}
