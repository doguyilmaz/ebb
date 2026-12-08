package app

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"io"
	"log"
	"os"
	"path/filepath"
	"time"

	"github.com/doguyilmaz/ebb/internal/history"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// saveLast writes r as the last scan and returns last.json as written, so
// Last can tell a scan this process saved from one another ebb saved.
func (a *App) saveLast(r *ScanResult) (os.FileInfo, error) {
	return a.saveLastWithTree(r, nil)
}

// A journal-only refresh can share the previous immutable tree. The work
// lease excludes other ebb writers, and the recorded file identity detects
// missing, replaced or edited state files before publishing new metadata.
func (a *App) saveLastWithTree(r, previous *ScanResult) (os.FileInfo, error) {
	path := a.statePath("last.tree")
	var savedTree os.FileInfo
	if previous != nil && r.Tree == previous.Tree && previous.savedTree != nil {
		if current, err := os.Lstat(path); err == nil && current.Mode().IsRegular() && current.Mode().Perm() == 0o600 && sameSave(current, previous.savedTree) {
			savedTree = current
		}
	}
	if savedTree == nil {
		if err := state.WriteAtomicFrom(path, 0o600, func(w io.Writer) error {
			compressed := bufio.NewWriterSize(w, 256<<10)
			if err := r.Tree.Save(compressed); err != nil {
				return err
			}
			return compressed.Flush()
		}); err != nil {
			return nil, err
		}
		savedTree = fileNow(path)
	}
	if err := state.SaveJSON(a.statePath("last.json"), r); err != nil {
		return nil, err
	}
	r.savedTree = savedTree
	return fileNow(a.statePath("last.json")), nil
}

// fileNow is the state file at path as it is on disk now; nil when it is
// not there.
func fileNow(path string) os.FileInfo {
	fi, err := os.Stat(path)
	if err != nil {
		return nil
	}
	return fi
}

// sameSave reports whether two looks at a state file saw the same save.
// Every save writes a new file and renames it into place, so a newer save is
// another file.
func sameSave(x, y os.FileInfo) bool {
	return os.SameFile(x, y) && x.Size() == y.Size() && x.ModTime().Equal(y.ModTime())
}

// Loading the baseline after a cancellation keeps the stopped outcome.
// A replacement published by another process supersedes that outcome.
func (a *App) acceptSavedResultLocked(r *ScanResult, saved os.FileInfo) {
	if errors.Is(a.scanErr, ErrScanStopped) && !sameSave(a.stoppedSave, saved) {
		a.scanErr, a.stoppedSave = nil, nil
	}
	a.cur, a.curFile = r, saved
}

// lastLoad is a read of the saved scan under way, shared by every caller that
// needs it meanwhile.
type lastLoad struct {
	done chan struct{}
	r    *ScanResult
	err  error
}

// Last returns the most recent scan, from memory or from the state folder.
// Callers that arrive while the saved scan is read wait for that read instead
// of loading a copy of their own: the tree of a whole disk takes ~100 MB in
// memory, and the window asks for several things at once when it opens.
//
// A scan or a cleanup run in a terminal saves its result from a process of
// its own, so the one in memory is read again once last.json is another save
// than the one it came from. Not while this process scans or cleans: that
// sets a result of its own, newer than what is on disk, and a cleanup edits
// the one in memory.
func (a *App) Last() (*ScanResult, error) {
	return a.last(context.Background())
}

func (a *App) last(ctx context.Context) (*ScanResult, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	a.mu.Lock()
	// Looked at under the lock, so it is never older than a save this
	// process made and recorded meanwhile.
	saved := fileNow(a.statePath("last.json"))
	cur := a.cur
	if a.workActive {
		a.mu.Unlock()
		if cur != nil {
			return cur, nil
		}
		return nil, ErrNeverScanned
	}
	if cur != nil && (sameSave(saved, a.curFile) || a.running || a.cleaning) {
		a.mu.Unlock()
		return cur, nil
	}
	if l := a.loading; l != nil {
		a.mu.Unlock()
		return l.wait(ctx)
	}
	async := ctx.Done() != nil
	if async && a.shutdown != nil {
		a.mu.Unlock()
		return nil, ErrShuttingDown
	}
	// The error is what waiters get if the read panics.
	l := &lastLoad{done: make(chan struct{}), err: ErrNeverScanned}
	a.loading = l
	gen := a.curGen
	if async {
		// The App owns the shared load. A canceled search stops waiting,
		// and other readers can still use the one admitted disk read.
		a.operations.Add(1)
	}
	a.mu.Unlock()
	if async {
		go func() {
			defer a.operations.Done()
			defer func() {
				if failure := recover(); failure != nil {
					log.Printf("ebb: saved scan load failed: %v", failure)
				}
			}()
			a.readAndPublishLast(l, cur, saved, gen)
		}()
		return l.wait(ctx)
	}
	a.readAndPublishLast(l, cur, saved, gen)
	return l.r, l.err
}

func (l *lastLoad) wait(ctx context.Context) (*ScanResult, error) {
	select {
	case <-l.done:
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		return l.r, l.err
	case <-ctx.Done():
		return nil, ctx.Err()
	}
}

func (a *App) readAndPublishLast(l *lastLoad, cur *ScanResult, saved os.FileInfo, gen uint64) {
	defer func() {
		reloaded := false
		a.mu.Lock()
		a.loading = nil
		switch {
		case a.curGen != gen:
			// A scan finished during the read, and its result is newer.
			if a.cur != nil {
				l.r, l.err = a.cur, nil
			}
		case cur == nil:
			if l.err == nil {
				a.acceptSavedResultLocked(l.r, saved)
			}
		case l.err == nil && !a.running && !a.cleaning:
			a.acceptSavedResultLocked(l.r, saved)
			a.curGen++
			// Packages are kept per scan ID, and a cleanup in another
			// process saves what is left under the same ID.
			a.dropPackages()
			reloaded = true
		default:
			// The newer save could not be read, or a scan or cleanup began
			// here meanwhile: keep the result in memory.
			l.r, l.err = cur, nil
		}
		a.mu.Unlock()
		close(l.done)
		if reloaded {
			// Follow changes from where the new scan left off, as a server
			// started now would.
			a.rewatch(l.r)
			a.mu.Lock()
			notify := a.externalReload
			a.mu.Unlock()
			if notify != nil {
				notify(l.r)
			}
		}
	}()
	l.r, l.err = readLast(a)
}

// readLast reads the saved scan from the state folder. A variable so a test
// can hold a read open while other callers arrive.
var readLast = func(a *App) (*ScanResult, error) {
	var r ScanResult
	if err := state.LoadJSON(a.statePath("last.json"), &r); err != nil {
		if state.IsNotExist(err) {
			return nil, ErrNeverScanned
		}
		return nil, fmt.Errorf("%w (the saved scan could not be read: %v)", ErrNeverScanned, err)
	}
	if r.Meta.ReadCoverage == nil && r.ProblemCount > 0 {
		if r.Meta.Incremental {
			// The old combined count can include errors from several scans.
			r.Meta.ReadCoverage = &history.ScanReadCoverage{Earlier: true}
		} else {
			r.Meta.ReadCoverage = &history.ScanReadCoverage{Skipped: uint64(r.ProblemCount)}
		}
	}
	f, err := os.Open(a.statePath("last.tree"))
	if err != nil {
		return nil, ErrNeverScanned
	}
	defer f.Close()
	// Batch reads of the compressed snapshot before gzip decodes it.
	if r.Tree, err = tree.Load(bufio.NewReaderSize(f, 128<<10)); err != nil {
		return nil, fmt.Errorf("%w (the saved scan could not be read: %v)", ErrNeverScanned, err)
	}
	r.savedTree, _ = f.Stat()
	return &r, nil
}

// Current reuses the last scan when it covers the same root and is younger
// than maxAge, and scans otherwise.
func (a *App) Current(ctx context.Context, maxAge time.Duration, opt ScanOptions, progress func(walk.Progress)) (*ScanResult, error) {
	root := opt.Root
	if root == "" {
		root = a.DefaultRoot()
	}
	root, _ = filepath.Abs(a.Links.Real(root))
	if last, err := a.Last(); err == nil && a.Links.Display(last.Meta.Root) == a.Links.Display(root) && a.Env.Now().Sub(last.Meta.Time) < maxAge {
		return last, nil
	}
	return a.Scan(ctx, opt, progress)
}
