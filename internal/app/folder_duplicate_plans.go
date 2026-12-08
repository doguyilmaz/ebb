package app

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"time"

	"github.com/doguyilmaz/ebb/internal/clean"
)

var ErrFolderDuplicatesChanged = errors.New("folder duplicate selection changed; search again before reviewing removal")

func (a *App) planFolderDuplicates(ctx context.Context, req clean.Request) (*clean.Plan, error) {
	if req.Duplicates == nil || req.AppInspection != "" || req.App != "" || req.AppPaths != nil || len(req.Paths) != 0 || len(req.FindingIDs) != 0 || req.Preset != "" {
		return nil, errors.New("a folder review needs only its live search and one keeper per selected match")
	}
	selection := *req.Duplicates
	selection.KeepPaths = slices.Clone(selection.KeepPaths)
	cfg := a.reloadConfig()
	configStamp := a.appInspectionConfigStamp(cfg)
	a.mu.Lock()
	search := a.folderSearches[req.FolderSearch]
	if err := a.folderReviewOwnerLocked(req.FolderSearch, search); err != nil {
		a.mu.Unlock()
		return nil, err
	}
	matches, expires := search.result, search.state.Expires
	finish, err := a.reserveWorkLocked()
	a.mu.Unlock()
	if err != nil {
		return nil, err
	}
	defer finish()
	proof, err := matches.Selection(ctx, selection.ResultTime, selection.KeepPaths, selection.ExplicitCopyGroups())
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrFolderDuplicatesChanged, err)
	}
	id := req.FolderSearch
	proof, err = proof.BindOwner(func() error {
		a.mu.Lock()
		defer a.mu.Unlock()
		// Do not capture matches: a cancelled/evicted cache must release all
		// unrelated groups, even while a small selected review still exists.
		return a.folderReviewOwnerLocked(id, search)
	})
	if err != nil {
		return nil, err
	}
	// One verified folder scope avoids resolving every selected filename for
	// every guard check. The private proof still derives and checks exact extras.
	roots := []string{proof.RootPath()}
	pl := &clean.Planner{Env: a.Env, Links: a.Links, Roots: roots, Protect: cfg.Clean.Protect, AutoExecute: "never"}
	plan, err := pl.PlanFolderDuplicates(ctx, proof, req.Source)
	if err != nil {
		return nil, err
	}
	if expires.Before(plan.Expires) {
		plan.Expires = expires
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if err := a.admissionErrorLocked(); err != nil {
		return nil, err
	}
	if err := a.folderReviewOwnerLocked(id, search); err != nil {
		return nil, err
	}
	if search.result != matches {
		return nil, ErrNoFolderSearch
	}
	if a.plans == nil {
		a.plans = map[string]*planEntry{}
	}
	var retained uint64
	for id, pending := range a.plans {
		if !pending.running && (pending.ran || !a.Env.Now().Before(pending.plan.Expires)) {
			pending.retirePrivateProofs()
			delete(a.plans, id)
			continue
		}
		retained += pending.folderDuplicates.RetainedBytes()
	}
	if retained+proof.RetainedBytes() > 64<<20 {
		return nil, errors.New("finish or discard existing folder reviews before creating another")
	}
	entry := &planEntry{plan: plan, folderDuplicates: proof, folderOwner: search, appInspectionConfig: configStamp, localOnly: true}
	a.plans[plan.ID] = entry
	entry.privateProofExpiry = time.AfterFunc(plan.Expires.Sub(a.Env.Now()), func() {
		a.mu.Lock()
		defer a.mu.Unlock()
		if a.plans[plan.ID] == entry && !entry.running {
			entry.retirePrivateProofs()
		}
	})
	return plan, nil
}

func (a *App) folderReviewOwnerLocked(id string, search *folderSearchEntry) error {
	if a.shutdown != nil {
		return ErrShuttingDown
	}
	if search == nil || a.folderSearches[id] != search || search.state.State != "ready" || search.result == nil || !a.Env.Now().Before(search.state.Expires) {
		return ErrNoFolderSearch
	}
	return nil
}

func (a *App) executeFolderDuplicates(ctx context.Context, entry *planEntry, plan *clean.Plan, fn func(clean.Event)) (clean.Result, error) {
	if !a.Env.Now().Before(plan.Expires) {
		return clean.Result{}, clean.ErrExpired
	}
	if plan.NeedsApproval && !plan.Approved {
		return clean.Result{}, clean.ErrNeedsApproval
	}
	proof := entry.folderDuplicates
	if err := proof.CheckOwner(ctx); err != nil {
		return clean.Result{}, err
	}
	cfg := a.reloadConfig()
	if a.appInspectionConfigStamp(cfg) != entry.appInspectionConfig {
		return clean.Result{}, fmt.Errorf("%w: cleanup settings changed", ErrFolderDuplicatesChanged)
	}
	roots := []string{proof.RootPath()}
	planner := &clean.Planner{Env: a.Env, Links: a.Links, Protect: cfg.Clean.Protect, Roots: roots, AutoExecute: "never"}
	fresh, err := planner.PlanFolderDuplicates(ctx, proof, plan.Source)
	if err != nil {
		return clean.Result{}, fmt.Errorf("%w: %v", ErrFolderDuplicatesChanged, err)
	}
	if len(fresh.Items) != len(plan.Items) {
		return clean.Result{}, ErrFolderDuplicatesChanged
	}
	for n, current := range fresh.Items {
		old := plan.Items[n]
		if current.Path != old.Path || current.Dev != old.Dev || current.Ino != old.Ino || current.Bytes != old.Bytes || current.Blocked != old.Blocked || current.Action.Kind != old.Action.Kind {
			return clean.Result{}, ErrFolderDuplicatesChanged
		}
	}
	if a.appInspectionConfigStamp(a.reloadConfig()) != entry.appInspectionConfig {
		return clean.Result{}, ErrFolderDuplicatesChanged
	}
	ex := &clean.Executor{Env: a.Env, Log: a.OpLog(), Trash: clean.NewTrasher(a.Env), Links: a.Links,
		Guard: clean.Guard{Home: a.Env.Home(), Roots: roots, Protect: cfg.Clean.Protect, Keep: clean.OwnDirs(a.Env)}}
	res, err := ex.Execute(ctx, plan, fn)
	if errors.Is(err, clean.ErrNeedsApproval) || errors.Is(err, clean.ErrExpired) {
		return res, err
	}
	a.mu.Lock()
	entry.ran = true
	if owner := entry.folderOwner; owner != nil && owner.result != nil && a.folderSearches[owner.state.ID] == owner {
		owner.retire("expired")
	}
	entry.retirePrivateProofs()
	// The old display result also becomes stale after a completed/partial
	// attempt. A later review requires a new search, not that old file list.
	a.mu.Unlock()
	if last, lerr := a.refreshWorkSnapshot(); lerr == nil {
		if slices.ContainsFunc(res.Ops, func(op clean.Op) bool {
			return op.Result == "done" && within(a.Links.Real(op.Path), last.Tree.RootPath())
		}) {
			if refreshErr := a.afterClean(last, res); refreshErr != nil {
				err = errors.Join(err, fmt.Errorf("the disk view could not be refreshed after duplicate removal: %w", refreshErr))
			}
		}
	} else if !errors.Is(lerr, ErrNeverScanned) || fileNow(a.statePath("last.json")) != nil {
		err = errors.Join(err, fmt.Errorf("the saved disk view could not be read after duplicate removal: %w", lerr))
	}
	return res, err
}
