package app

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"time"

	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/fsevents"
	"github.com/doguyilmaz/ebb/internal/history"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

type ScanOptions struct {
	Root                 string
	ExpectedRootIdentity string
	Threads              int
	Gentle               bool
	// Full reads every folder even when the folders changed since the last scan are known.
	Full bool
}

type ScanResult struct {
	Meta             history.Meta      `json:"meta"`
	Tree             *tree.Tree        `json:"-"`
	Volume           volume.Breakdown  `json:"volume"`
	Findings         []finding.Finding `json:"findings"`
	Problems         []walk.Problem    `json:"problems,omitempty"`
	ProblemCount     int               `json:"problemCount"`
	Errors           []string          `json:"errors,omitempty"` // checks that could not run
	boundRefreshSafe bool              // in-process baseline observed without file provider or mount boundaries
	savedTree        os.FileInfo       // disk identity of this immutable tree, when known
}

const keepProblems = 1000

// Scan walks root, accounts for the volume, runs every detector and saves
// the result as the last scan and as a history snapshot.
func (a *App) Scan(ctx context.Context, opt ScanOptions, progress func(walk.Progress)) (*ScanResult, error) {
	root := opt.Root
	if root == "" {
		root = a.DefaultRoot()
	}
	finish, err := a.begin(a.Links.Display(root))
	if err != nil {
		return nil, err
	}
	defer finish()
	res, err := a.scan(ctx, opt, progress)
	a.end(err)
	return res, err
}

func (a *App) scan(ctx context.Context, opt ScanOptions, progress func(walk.Progress)) (result *ScanResult, err error) {
	ctx, timing := a.beginScanTiming(ctx)
	if timing != nil {
		defer func() { timing.finish(result) }()
	}
	root := opt.Root
	if root == "" {
		root = a.DefaultRoot()
	}
	root, err = filepath.Abs(a.Links.Real(root))
	if err != nil {
		return nil, err
	}
	threads := opt.Threads
	if threads == 0 {
		threads = a.Config().Scan.Threads
	}
	if !opt.Full && ctx.Err() == nil {
		start := timing.begin()
		last, err := a.refreshWorkSnapshot()
		timing.record("refreshSnapshot", start)
		if err != nil {
			opt.Full = true
		} else if opt.ExpectedRootIdentity == "" && last.Tree.RootPath() == root {
			// A change check from another local client inherits the saved
			// selection instead of silently losing its filesystem constraint.
			opt.ExpectedRootIdentity = last.Meta.RootIdentity
		}
	}
	wopt := walk.Options{Root: root, Threads: threads, Gentle: opt.Gentle, ExpectedRootIdentity: opt.ExpectedRootIdentity}
	if !opt.Full {
		if progress != nil {
			progress(walk.Progress{Phase: "checking-changes", Path: root})
		}
		if out, ok, err := a.update(ctx, root, wopt, progress); ok {
			return out, err
		}
		if err := ctx.Err(); err != nil {
			return nil, err
		}
	}
	// Taken before the walk, so whatever changes while it runs is replayed by the next update.
	eventID, uuid := fsevents.Current(), fsevents.UUID(root)
	started := a.Env.Now()
	if progress != nil {
		progress(walk.Progress{Phase: "reading-files", Path: root})
	}
	start := timing.begin()
	session, err := walk.Start(ctx, wopt)
	if err != nil {
		return nil, err
	}
	var query *volume.APFSQuery
	if !opt.Gentle {
		query = volume.StartAPFSQuery(ctx, a.Env, root)
		defer query.Close()
	}
	a.mu.Lock()
	a.liveWalk = &liveWalk{ctx: ctx, tree: session.Tree()}
	a.mu.Unlock()
	res, err := session.Follow(100*time.Millisecond, progress)
	a.mu.Lock()
	a.liveWalk = nil
	a.mu.Unlock()
	timing.record("fullWalk", start)
	if err != nil {
		return nil, err
	}
	meta := history.Meta{Elapsed: res.Elapsed, Dirs: res.Dirs, Files: res.Files, EventID: eventID, FSEvents: uuid}
	if res.OnlineOnlyFiles != 0 || res.OnlineOnlyFolders != 0 {
		meta.OnlineOnly = &history.ScanOnlineOnly{Files: res.OnlineOnlyFiles, Folders: res.OnlineOnlyFolders}
	}
	if len(res.Problems) > 0 {
		meta.ReadCoverage = &history.ScanReadCoverage{Skipped: uint64(len(res.Problems))}
	}
	if progress != nil {
		progress(walk.Progress{Phase: "analyzing", Path: root, Dirs: res.Dirs, Files: res.Files, Bytes: res.Tree.Node(res.Tree.Root()).Alloc, Problems: uint64(len(res.Problems)), Elapsed: res.Elapsed})
	}
	cleanBoundBaseline := opt.ExpectedRootIdentity != "" && !res.HasStorageBoundaries && len(res.Problems) == 0
	out, err := a.conclude(ctx, root, res.Tree, res.Problems, started, meta, opt.ExpectedRootIdentity, cleanBoundBaseline, nil, query)
	if err != nil {
		return nil, err
	}
	a.rewatch(out)
	return out, nil
}

// update lists again only the folders changed since the last scan of root.
// ok is false when that is not known or not worth it; then the caller scans
// everything.
func (a *App) update(ctx context.Context, root string, opt walk.Options, progress func(walk.Progress)) (*ScanResult, bool, error) {
	timing := timingForScan(ctx)
	last, err := a.Last()
	if err != nil || last.Tree.RootPath() != root {
		return nil, false, nil
	}
	if opt.ExpectedRootIdentity != "" {
		if err := walk.VerifyScanRootIdentity(ctx, root, opt.ExpectedRootIdentity); err != nil {
			return nil, true, err
		}
		// The existing stream uses host-wide event IDs. Only use a live,
		// same-device baseline on the system volume for a selected folder.
		// Other volumes keep their independently bound full scan.
		if last.Meta.RootIdentity != opt.ExpectedRootIdentity || !last.boundRefreshSafe ||
			last.Meta.FSEvents == "" || fsevents.UUID(dataVolume) != last.Meta.FSEvents || fsevents.UUID(root) != last.Meta.FSEvents {
			return nil, false, nil
		}
		if _, err := walk.ReadInspectionParent(ctx, root); err != nil {
			return nil, false, nil
		}
	}
	set, from, ok := a.changesSince(ctx, last, opt.Gentle, func(elapsed time.Duration) {
		if progress != nil {
			progress(walk.Progress{Phase: "checking-changes", Path: root, Elapsed: elapsed})
		}
	})
	if !ok {
		return nil, false, nil
	}
	started := a.Env.Now()
	working := last.Tree
	if len(set.dirs)+len(set.subtrees) > 0 {
		start := timing.begin()
		working = last.Tree.Copy()
		timing.record("copyTree", start)
	}
	out, err := func() (*ScanResult, error) {
		start := timing.begin()
		res, err := walk.UpdateWith(ctx, working, set.dirs, set.subtrees, opt, 100*time.Millisecond, progress)
		timing.record("incrementalWalk", start)
		if err != nil {
			return nil, err
		}
		problems := append(slices.Clone(last.Problems), res.Problems...)
		meta := history.Meta{Elapsed: res.Elapsed, Dirs: last.Meta.Dirs, Files: uint64(working.Node(working.Root()).Files),
			EventID: max(set.last, last.Meta.EventID), FSEvents: last.Meta.FSEvents, Incremental: true, Changed: res.Dirs}
		// A journal-only check kept the entire inventory. A partial walk on a
		// legacy, unbound scan cannot recount entries in untouched folders.
		if len(set.dirs)+len(set.subtrees) == 0 {
			meta.OnlineOnly = last.Meta.OnlineOnly
			meta.ReadCoverage = last.Meta.ReadCoverage
		} else if len(res.Problems) > 0 || last.Meta.ReadCoverage != nil {
			meta.ReadCoverage = &history.ScanReadCoverage{Skipped: uint64(len(res.Problems)), Earlier: last.Meta.ReadCoverage != nil}
		}
		if progress != nil {
			progress(walk.Progress{Phase: "analyzing", Path: root, Dirs: res.Dirs, Files: res.Files, Bytes: res.Tree.Node(res.Tree.Root()).Alloc, Problems: uint64(len(res.Problems)), Elapsed: res.Elapsed})
		}
		return a.conclude(ctx, root, working, problems, started, meta, opt.ExpectedRootIdentity, last.boundRefreshSafe, last, nil)
	}()
	if err != nil {
		// The published result stays intact. Retry the same changed paths on
		// the next scan instead of reloading the full saved arena after failure.
		from.putBack(set)
		if errors.Is(err, walk.ErrBoundUpdateNeedsFull) || errors.Is(err, walk.ErrSharedUpdateNeedsFull) {
			return nil, false, nil
		}
	}
	return out, true, err
}

// conclude turns a finished tree into a scan result: what the volume holds,
// the findings, a history snapshot and the saved last scan.
func (a *App) conclude(ctx context.Context, root string, t *tree.Tree, problems []walk.Problem, started time.Time, meta history.Meta, expectedRoot string, boundRefreshSafe bool, previous *ScanResult, query *volume.APFSQuery) (*ScanResult, error) {
	timing := timingForScan(ctx)
	if err := walk.VerifyScanRootIdentity(ctx, root, expectedRoot); err != nil {
		return nil, err
	}
	start := timing.begin()
	vol, _ := volume.Inspect(ctx, a.Env, root, query)
	timing.record("inspectVolume", start)
	rootNode := t.Node(t.Root())
	scanned := rootNode.Alloc
	// Attribution uses unique bytes: allocated sizes count every clone copy,
	// which would hide part of what the scan could not see.
	if root == dataVolume || root == "/" {
		vol.Attribute(rootNode.Unique)
	} else {
		vol.Scanned = rootNode.Unique
	}
	start = timing.begin()
	findings, errs := a.inspectFindings(ctx, t, vol, started, expectedRoot)
	timing.record("inspectFindings", start)
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	var errText []string
	for _, e := range errs {
		if errors.Is(e, errInspectionHomeChanged) {
			return nil, e
		}
		errText = append(errText, e.Error())
	}
	meta.Time, meta.Root, meta.Used, meta.Free, meta.Scanned = started, a.Links.Display(root), vol.Used, vol.Free, scanned
	meta.RootIdentity = expectedRoot
	meta.Dirs = t.DirectoryCount()
	out := &ScanResult{Meta: meta, Tree: t, Volume: vol, Findings: findings, Problems: problems, ProblemCount: len(problems), Errors: errText,
		boundRefreshSafe: boundRefreshSafe}
	if len(out.Problems) > keepProblems {
		out.Problems = out.Problems[:keepProblems]
	}
	start = timing.begin()
	snap := &history.Snapshot{Meta: out.Meta, Volume: vol, Dirs: history.FromTree(t, 10<<20, a.Links.Display)}
	timing.record("buildHistory", start)
	if err := walk.VerifyScanRootIdentity(ctx, root, expectedRoot); err != nil {
		return nil, err
	}
	start = timing.begin()
	err := a.History.Save(snap)
	timing.record("saveHistory", start)
	if err != nil {
		return nil, err
	}
	out.Meta.ID = snap.Meta.ID
	start = timing.begin()
	saved, err := a.saveLastWithTree(out, previous)
	timing.record("saveLast", start)
	if err != nil {
		return nil, err
	}
	a.mu.Lock()
	a.cur, a.curGen, a.curFile = out, a.curGen+1, saved
	a.mu.Unlock()
	return out, nil
}
