package app

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

type planEntry struct {
	plan                 *clean.Plan
	scanSource           reviewScanSource
	ran                  bool
	running              bool
	appInspection        *apps.InspectionProof
	folderDuplicates     *dupes.FolderSelection
	folderOwner          *folderSearchEntry
	duplicateReviewError error
	appPresence          *appPresenceSession
	appCandidate         string
	appInspectionConfig  [32]byte
	appInspectionChanged bool
	localOnly            bool
	privateProofExpiry   *time.Timer
}

// Ordinary reviews carry the selected location and any filesystem identity from the scan
// that supplied their targets. Independent app and folder reviews use their
// own provenance and leave this empty.
type reviewScanSource struct{ path, identity string }

func (r *ScanResult) reviewSource() reviewScanSource {
	return reviewScanSource{path: r.Tree.RootPath(), identity: r.Meta.RootIdentity}
}

func (s reviewScanSource) verify(ctx context.Context, current *ScanResult) error {
	if s.identity != "" && s != current.reviewSource() {
		return walk.ErrScanRootChanged
	}
	return walk.VerifyScanRootIdentity(ctx, s.path, s.identity)
}

var ErrNoPlan = errors.New("no such plan (plans expire after 10 minutes)")
var ErrFindingScanChanged = errors.New("A newer scan changed these cleanup items. Review the refreshed list and select the items again.")
var ErrPathScanChanged = errors.New("A newer scan is available. Select your files again in Browse before reviewing cleanup.")

func (a *App) OpLog() *clean.OpLog { return clean.OpenOpLog(sys.StateDir(a.Env)) }

func (a *App) guard(r *ScanResult) clean.Guard {
	return clean.Guard{Home: a.Env.Home(), Roots: []string{r.Tree.RootPath()}, Protect: a.reloadConfig().Clean.Protect, Keep: clean.OwnDirs(a.Env)}
}

func (a *App) Plan(req clean.Request) (*clean.Plan, error) {
	return a.PlanContext(context.Background(), req)
}

func (a *App) PlanContext(ctx context.Context, req clean.Request) (*clean.Plan, error) {
	access, err := a.serviceAccess()
	if err != nil {
		return nil, err
	}
	defer access.Close()
	a.mu.Lock()
	admission := a.admissionErrorLocked()
	a.mu.Unlock()
	if admission != nil {
		return nil, admission
	}
	if req.AppInspection != "" {
		return a.planAppInspection(ctx, req)
	}
	if req.FolderSearch != "" {
		return a.planFolderDuplicates(ctx, req)
	}
	r, err := a.last(ctx)
	if err != nil {
		return nil, err
	}
	if len(req.FindingIDs) != 0 && req.FindingScanID != "" && req.FindingScanID != r.Meta.ID {
		return nil, ErrFindingScanChanged
	}
	if len(req.Paths) != 0 && req.PathScanID != "" && req.PathScanID != r.Meta.ID {
		return nil, ErrPathScanChanged
	}
	source := r.reviewSource()
	if err := a.verifyCleanupSource(ctx, source, r, true); err != nil {
		return nil, err
	}
	cfg := a.reloadConfig()
	pl := &clean.Planner{Env: a.Env, Tree: r.Tree, Links: a.Links, Findings: a.View(r).Findings, Rules: a.Rules,
		Protect: cfg.Clean.Protect, Roots: []string{r.Tree.RootPath()}, AutoExecute: cfg.MCP.AutoExecute}
	if req.Duplicates != nil {
		a.mu.Lock()
		pl.DuplicateResult, _ = a.lastDupes()
		a.mu.Unlock()
	}
	if req.App != "" {
		pl.Apps, _ = apps.Source{Env: a.Env, Tree: r.Tree, Links: a.Links}.Installed(ctx)
	}
	p, err := pl.PlanContext(ctx, req)
	if err != nil {
		return nil, err
	}
	if err := a.verifyCleanupSource(ctx, source, r, onlyKeptOrManual(p.Items)); err != nil {
		return nil, err
	}
	if err := a.verifyCleanupTargets(ctx, source, p.Items); err != nil {
		return nil, err
	}
	if source.identity != "" {
		p.ScanLocation = &clean.PlanScanLocation{Path: r.Meta.Root, Identity: source.identity}
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	// Planning may have loaded a large snapshot while handoff began. Register
	// the review under that same gate, so no late plan is silently abandoned.
	if err := a.admissionErrorLocked(); err != nil {
		return nil, err
	}
	if len(req.Paths) != 0 && req.PathScanID != "" && a.cur != nil && req.PathScanID != a.cur.Meta.ID {
		return nil, ErrPathScanChanged
	}
	if a.plans == nil {
		a.plans = map[string]*planEntry{}
	}
	now := a.Env.Now()
	for id, e := range a.plans {
		if !e.running && !now.Before(e.plan.Expires) {
			e.retirePrivateProofs()
			delete(a.plans, id)
		}
	}
	a.plans[p.ID] = &planEntry{plan: p, scanSource: source}
	return p, nil
}

func (a *App) GetPlan(id string) (*clean.Plan, error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	e, ok := a.plans[id]
	if !ok {
		return nil, ErrNoPlan
	}
	if e.appInspectionChanged {
		return nil, ErrAppInspectionChanged
	}
	p := *e.plan
	return &p, nil
}

// Pending lists plans made elsewhere (an agent, the CLI) that wait for the
// person's approval, oldest first.
func (a *App) Pending() []clean.Plan {
	a.mu.Lock()
	defer a.mu.Unlock()
	now := a.Env.Now()
	out := []clean.Plan{}
	for _, e := range a.plans {
		if p := *e.plan; !e.localOnly && e.duplicateReviewError == nil && p.NeedsApproval && !p.Approved && !e.ran && !e.running && p.Source != "ui" && p.Source != "native-apps" && p.Source != "native-app-reset" && now.Before(p.Expires) {
			out = append(out, p)
		}
	}
	slices.SortFunc(out, func(x, y clean.Plan) int { return x.Created.Compare(y.Created) })
	return out
}

func (a *App) PlanNeedsLocalOwner(id string) bool {
	a.mu.Lock()
	defer a.mu.Unlock()
	entry := a.plans[id]
	return entry != nil && entry.localOnly
}

// Approve records the person's yes for a plan made elsewhere (the MCP server).
func (a *App) Approve(id string) (*clean.Plan, error) {
	return a.ApproveContext(context.Background(), id)
}

func (a *App) ApproveContext(ctx context.Context, id string) (*clean.Plan, error) {
	access, err := a.serviceAccess()
	if err != nil {
		return nil, err
	}
	defer access.Close()
	a.mu.Lock()
	entry := a.plans[id]
	var folderProof *dupes.FolderSelection
	var savedPlan clean.Plan
	if entry != nil {
		folderProof = entry.folderDuplicates
		savedPlan = *entry.plan
	}
	a.mu.Unlock()
	var duplicateErr error
	if entry != nil && entry.scanSource.path != "" {
		current, err := a.last(ctx)
		if err != nil {
			return nil, err
		}
		if err := a.verifyCleanupSource(ctx, entry.scanSource, current, onlyKeptOrManual(savedPlan.Items)); err != nil {
			return nil, err
		}
		if err := a.verifyCleanupTargets(ctx, entry.scanSource, savedPlan.Items); err != nil {
			if !errors.Is(err, ErrReviewItemUnavailable) || len(savedPlan.DuplicateKeepPaths) == 0 {
				return nil, err
			}
			// A saved exact-copy review that loses a selected file must still
			// retire its proof and direct the client back to duplicate search.
			duplicateErr = fmt.Errorf("%w: %v", clean.ErrDuplicateResultChanged, err)
		}
	}
	if folderProof != nil {
		if err := folderProof.Revalidate(ctx); err != nil {
			duplicateErr = fmt.Errorf("%w: %v", ErrFolderDuplicatesChanged, err)
		}
	} else if duplicateErr == nil && len(savedPlan.DuplicateKeepPaths) > 0 {
		duplicateErr = savedPlan.CheckDuplicateFiles(ctx, a.Links)
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	if err := a.admissionErrorLocked(); err != nil {
		return nil, err
	}
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	e, ok := a.plans[id]
	if !ok {
		return nil, ErrNoPlan
	}
	if e.running {
		return nil, ErrPlanRunning
	}
	if e.ran {
		return nil, ErrPlanFinished
	}
	if !a.Env.Now().Before(e.plan.Expires) {
		return nil, clean.ErrExpired
	}
	if e.appInspectionChanged {
		return nil, ErrAppInspectionChanged
	}
	if e.localOnly && e.appInspection == nil && e.folderDuplicates == nil {
		return nil, clean.ErrExpired
	}
	if e.folderOwner != nil {
		if err := a.folderReviewOwnerLocked(e.folderOwner.state.ID, e.folderOwner); err != nil {
			return nil, err
		}
		if e.folderDuplicates != folderProof {
			return nil, clean.ErrExpired
		}
	}
	if duplicateErr != nil {
		e.plan.Approved = false
		e.duplicateReviewError = duplicateErr
	}
	// An overlapping approval may have read the files before this review was rejected.
	if e.duplicateReviewError != nil {
		return nil, e.duplicateReviewError
	}
	e.plan.Approved = true
	p := *e.plan
	return &p, nil
}

// Execute runs a plan once, then updates the saved scan so every view shows
// what is left.
func (a *App) Execute(ctx context.Context, id string, fn func(clean.Event)) (clean.Result, error) {
	// A scan edits the tree this updates afterwards, and two cleanups would
	// race on it and on the findings: one thing at a time, settled under one lock.
	a.mu.Lock()
	if err := a.admissionErrorLocked(); err != nil {
		a.mu.Unlock()
		return clean.Result{}, err
	}
	e, ok := a.plans[id]
	switch {
	case a.shutdown != nil:
		a.mu.Unlock()
		return clean.Result{}, ErrShuttingDown
	case !ok:
		a.mu.Unlock()
		return clean.Result{}, ErrNoPlan
	case e.running:
		a.mu.Unlock()
		return clean.Result{}, ErrPlanRunning
	case e.ran:
		a.mu.Unlock()
		return clean.Result{}, ErrPlanFinished
	case e.appInspectionChanged:
		a.mu.Unlock()
		return clean.Result{}, ErrAppInspectionChanged
	case a.running:
		a.mu.Unlock()
		return clean.Result{}, fmt.Errorf("%w: clean when it is done", ErrScanRunning)
	case a.cleaning:
		a.mu.Unlock()
		return clean.Result{}, ErrCleaning
	case a.dupes.running:
		a.mu.Unlock()
		return clean.Result{}, ErrSearching
	}
	finish, err := a.reserveWorkLocked()
	if err != nil {
		a.mu.Unlock()
		return clean.Result{}, err
	}
	a.cleaning = true
	e.running = true
	defer finish()
	// Approval and discard cannot change a plan once its execution is claimed.
	plan := *e.plan
	a.mu.Unlock()
	defer func() {
		a.mu.Lock()
		a.cleaning = false
		e.running = false
		if e.localOnly && (e.ran || !a.Env.Now().Before(e.plan.Expires)) {
			e.retirePrivateProofs()
		}
		a.mu.Unlock()
	}()
	releaseProtection, err := a.lockCleanupProtection()
	if err != nil {
		return clean.Result{}, err
	}
	defer releaseProtection()
	if e.localOnly {
		if e.folderDuplicates != nil {
			return a.executeFolderDuplicates(ctx, e, &plan, fn)
		}
		if e.appInspection == nil {
			return clean.Result{}, clean.ErrExpired
		}
		result, err := a.executeAppInspection(ctx, e, &plan, fn)
		if errors.Is(err, ErrAppInspectionChanged) && ctx.Err() == nil {
			a.mu.Lock()
			e.appInspectionChanged = true
			e.plan.Approved = false
			e.retirePrivateProofs()
			a.mu.Unlock()
		}
		return result, err
	}
	r, err := a.refreshWorkSnapshot()
	if err != nil {
		return clean.Result{}, err
	}
	allowRecordedProtection := onlyKeptOrManual(plan.Items)
	if err := a.verifyCleanupSource(ctx, e.scanSource, r, allowRecordedProtection); err != nil {
		return clean.Result{}, err
	}
	ex := &clean.Executor{Env: a.Env, Log: a.OpLog(), Trash: clean.NewTrasher(a.Env), Guard: a.guard(r), Links: a.Links}
	if e.scanSource.path != "" {
		ex.CheckLocation = func(ctx context.Context, item clean.Item) error {
			if err := a.verifyCleanupSource(ctx, e.scanSource, r, allowRecordedProtection); err != nil {
				return err
			}
			// Reobserve each target before it runs. A provider can change
			// scope after the review or between items in the same folder.
			return a.verifyCleanupTarget(ctx, e.scanSource, item, nil)
		}
	}
	res, err := ex.Execute(ctx, &plan, fn)
	if errors.Is(err, clean.ErrNeedsApproval) || errors.Is(err, clean.ErrExpired) {
		return res, err
	}
	a.mu.Lock()
	e.ran = true
	a.mu.Unlock()
	if !errors.Is(err, walk.ErrScanRootChanged) && !errors.Is(err, ErrReviewCloudRegistration) && !errors.Is(err, ErrReviewSyncScope) && !errors.Is(err, ErrReviewDirectoryChanged) && !errors.Is(err, ErrReviewOnlineOnly) && !errors.Is(err, ErrReviewItemUnavailable) {
		if uerr := a.afterClean(r, res); uerr != nil {
			err = errors.Join(err, fmt.Errorf("cleanup results could not be saved to the scan; scan again to refresh the displayed files: %w", uerr))
		}
	}
	return res, err
}

// afterClean removes what is gone from the tree and the findings.
func (a *App) afterClean(r *ScanResult, res clean.Result) error {
	source := r.reviewSource()
	if err := source.verify(context.Background(), r); err != nil {
		return err
	}
	updated := *r
	updated.Tree = r.Tree.Copy()
	r = &updated
	var gone []string
	refresh := map[string]bool{}
	sharedData := r.Tree.HasSharedGroups()
	trashRefresh := map[string]bool{}
	for _, op := range res.Ops {
		real := a.Links.Real(op.Path)
		if op.Action == "empty-trash" {
			if id, ok := r.Tree.Lookup(real); ok && r.Tree.Node(id).Kind == tree.KindDir {
				trashRefresh[real] = true
			}
			continue
		}
		if op.Result != "done" {
			continue
		}
		if _, err := os.Lstat(real); err == nil {
			continue
		}
		if id, ok := r.Tree.Lookup(real); ok && !sharedData {
			r.Tree.Write(func(w *tree.Writer) { w.Remove(id) })
		} else if id, ok := r.Tree.Lookup(filepath.Dir(real)); ok && r.Tree.Node(id).Kind == tree.KindDir {
			refresh[filepath.Dir(real)] = true
		}
		gone = append(gone, op.Path)
	}
	if len(refresh) > 0 || len(trashRefresh) > 0 {
		dirs := make([]string, 0, len(refresh))
		for dir := range refresh {
			dirs = append(dirs, dir)
		}
		subtrees := make([]string, 0, len(trashRefresh))
		for dir := range trashRefresh {
			subtrees = append(subtrees, dir)
		}
		out, err := walk.Update(context.Background(), r.Tree, dirs, subtrees, walk.Options{Root: r.Tree.RootPath(), Threads: a.Config().Scan.Threads, ExpectedRootIdentity: source.identity})
		if err != nil {
			return err
		}
		r.Tree = out.Tree
	}
	a.mu.Lock()
	var kept []finding.Finding
	for _, f := range r.Findings {
		had := len(f.Targets) > 0
		f.Targets = slices.DeleteFunc(slices.Clone(f.Targets), func(t finding.Target) bool {
			return slices.ContainsFunc(gone, func(g string) bool { return within(t.Path, g) })
		})
		if len(trashRefresh) > 0 && len(f.Actions) > 0 && f.Actions[0].Kind == "empty-trash" {
			f.Targets = refreshTrashTargets(r.Tree, f.Targets, a.Links.Real, trashRefresh)
		}
		if had && len(f.Targets) == 0 {
			continue
		}
		f.Total()
		kept = append(kept, f)
	}
	r.Findings = kept
	if len(gone) > 0 {
		a.dropPackages()
	}
	a.mu.Unlock()
	a.forgetCopies(gone)
	r.Tree.Compact()
	root := r.Tree.Node(r.Tree.Root())
	r.Meta.Scanned, r.Meta.Files = root.Alloc, uint64(root.Files)
	r.Meta.Dirs = r.Tree.DirectoryCount()
	if r.Tree.RootPath() == dataVolume || r.Tree.RootPath() == "/" {
		r.Volume.Attribute(root.Unique)
	} else {
		r.Volume.Scanned = root.Unique
	}
	if err := source.verify(context.Background(), r); err != nil {
		return err
	}
	saved, err := a.saveLast(r)
	if err != nil {
		return err
	}
	// Publish the completed working copy after it is durable. Existing readers
	// retain their coherent pre-cleanup result and stable node IDs.
	a.mu.Lock()
	a.cur, a.curFile, a.curGen = r, saved, a.curGen+1
	a.mu.Unlock()
	return nil
}

func refreshTrashTargets(t *tree.Tree, targets []finding.Target, real func(string) string, refreshed map[string]bool) []finding.Target {
	kept := targets[:0]
	for _, target := range targets {
		path := real(target.Path)
		if refreshed[path] {
			id, ok := t.Lookup(path)
			if !ok {
				continue
			}
			node := t.Node(id)
			if node.Kind != tree.KindDir {
				continue
			}
			if node.Flags&(tree.FlagDenied|tree.FlagPartial) == 0 {
				if len(t.Children(id)) == 0 {
					continue
				}
				target.Bytes, target.Alloc = t.Reclaimable(id), node.Alloc
			}
		}
		kept = append(kept, target)
	}
	return kept
}

func (a *App) Ops(limit int) ([]clean.Op, error) {
	log := a.OpLog()
	if err := a.recordInterruptedDeletion(log); err != nil {
		return nil, err
	}
	ops, err := log.List(limit)
	if err != nil {
		return nil, err
	}
	return a.mergeRestoreReceipts(ops, limit), nil
}

// Undo puts a trashed item back; the empty op ID means the latest one not
// put back yet.
func (a *App) Undo(opID string) error {
	return a.undo(opID, nil)
}

func (a *App) UndoReviewed(expected clean.Op) error {
	if expected.ID == "" {
		return clean.ErrReceiptChanged
	}
	return a.undo(expected.ID, &expected)
}

func (a *App) undo(opID string, expected *clean.Op) error {
	a.mu.Lock()
	if err := a.admissionErrorLocked(); err != nil {
		a.mu.Unlock()
		return err
	}
	switch {
	case a.shutdown != nil:
		a.mu.Unlock()
		return ErrShuttingDown
	case a.running:
		a.mu.Unlock()
		return ErrScanRunning
	case a.cleaning:
		a.mu.Unlock()
		return ErrCleaning
	case a.dupes.running:
		a.mu.Unlock()
		return ErrSearching
	}
	finish, err := a.reserveWorkLocked()
	if err != nil {
		a.mu.Unlock()
		return err
	}
	a.cleaning = true
	needsMergedHistory := opID == "" || len(a.restoreReceipts) != 0
	defer finish()
	a.mu.Unlock()
	defer func() { a.mu.Lock(); a.cleaning = false; a.mu.Unlock() }()
	if _, err := a.refreshWorkSnapshot(); err != nil {
		a.mu.Lock()
		hasSnapshot := a.cur != nil
		a.mu.Unlock()
		if hasSnapshot || !errors.Is(err, ErrNeverScanned) {
			return err
		}
	}
	log := a.OpLog()
	var ops []clean.Op
	if needsMergedHistory {
		ops, err = a.Ops(0)
	} else {
		err = a.recordInterruptedDeletion(log)
	}
	if err != nil {
		return err
	}

	if opID == "" {
		// A put back is logged as an op of its own, newer than the one it undid.
		undone := map[string]bool{}
		for _, op := range ops {
			if op.Action == "undo" && op.Result == "done" {
				undone[strings.TrimPrefix(op.ID, "undo-")] = true
			}
			if op.Action == "trash" && op.Result == "done" && !undone[op.ID] {
				opID = op.ID
				break
			}
		}
		if opID == "" {
			return errors.New("nothing to undo")
		}
	}
	op, restoreErr := clean.RestoreReviewed(a.Env, log, opID, expected)
	if op.ID == "" {
		return restoreErr
	}
	result := api.RestoreResult{Operation: op, ReceiptSaved: op.LogError == ""}
	if !result.ReceiptSaved {
		beforeID := ""
		var appendErr *clean.RestoreReceiptError
		if len(ops) > 0 {
			beforeID = ops[0].ID
		} else if errors.As(restoreErr, &appendErr) {
			beforeID = appendErr.PreviousID
		}
		a.rememberRestore(op, beforeID)
	}
	scanErr := a.refreshRestoredPath(op.Path)
	if scanErr != nil {
		result.ScanError = scanErr.Error()
	}
	if err := errors.Join(restoreErr, scanErr); err != nil {
		return &RestoreAttentionError{Result: result, Cause: err}
	}
	return nil
}

// Presets lists the built-in and custom presets with what each would free now.
func (a *App) Presets() []api.PresetView {
	var fs []finding.Finding
	if r, err := a.Last(); err == nil {
		fs = a.View(r).Findings
	}
	out := []api.PresetView{}
	for _, p := range a.Rules.Presets {
		v := api.PresetView{Preset: p}
		for _, f := range fs {
			if clean.PresetMatches(p, f) {
				v.Bytes += f.Bytes
			}
		}
		out = append(out, v)
	}
	return out
}
