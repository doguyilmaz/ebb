package app

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"time"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/clean"
)

var ErrAppInspectionChanged = errors.New("application inspection changed; inspect the app again")

func (a *App) planAppInspection(ctx context.Context, req clean.Request) (*clean.Plan, error) {
	if req.App == "" || req.AppPaths == nil || len(req.Paths) > 0 || len(req.FindingIDs) > 0 || req.Preset != "" || req.Duplicates != nil || req.FolderSearch != "" {
		return nil, errors.New("an application inspection needs its exact app path and an explicit app-item selection")
	}
	cfg := a.reloadConfig()
	configStamp := a.appInspectionConfigStamp(cfg)
	a.mu.Lock()
	entry := a.appInspections[req.AppInspection]
	if entry == nil || entry.result == nil || entry.state.State != "ready" || !a.Env.Now().Before(entry.state.Expires) {
		a.mu.Unlock()
		return nil, ErrNoAppInspection
	}
	inspection := entry.result
	if configStamp != entry.config {
		a.mu.Unlock()
		return nil, ErrAppInspectionChanged
	}
	if entry.presence != nil {
		if err := a.absentInspectionOwnerLocked(entry.presence, entry.candidate, entry.config); err != nil {
			a.mu.Unlock()
			return nil, ErrAppInspectionChanged
		}
	}
	if entry.state.Path != req.App {
		a.mu.Unlock()
		return nil, errors.New("application path does not belong to this inspection")
	}
	finish, err := a.reserveWorkLocked()
	a.mu.Unlock()
	if err != nil {
		return nil, err
	}
	defer finish()
	if err := inspection.Revalidate(ctx); err != nil {
		return nil, fmt.Errorf("%w: %v", ErrAppInspectionChanged, err)
	}
	application, scopes, err := inspection.Selection(*req.AppPaths)
	if err != nil {
		return nil, err
	}
	proof, err := inspection.Proof(*req.AppPaths)
	if err != nil {
		return nil, err
	}
	pl := &clean.Planner{Env: a.Env, Links: a.Links, Apps: []apps.App{application}, InspectionTrees: scopes, Protect: cfg.Clean.Protect, Roots: slices.Clone(*req.AppPaths), AutoExecute: cfg.MCP.AutoExecute}
	resolved := req
	resolved.AppInspection = ""
	plan, err := pl.PlanContext(ctx, resolved)
	if err != nil {
		return nil, err
	}
	// Every direct app removal, including data reset, is an explicit review.
	plan.NeedsApproval = true
	report := inspection.Summary()
	attachAppReviewContext(plan, report)
	plan.AppReview = appReviewScope(plan, report, a.Links)
	if entry.state.Expires.Before(plan.Expires) {
		plan.Expires = entry.state.Expires
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if err := a.admissionErrorLocked(); err != nil {
		return nil, err
	}
	if entry.result != inspection || !a.Env.Now().Before(entry.state.Expires) {
		return nil, ErrNoAppInspection
	}
	if entry.presence != nil && a.absentInspectionOwnerLocked(entry.presence, entry.candidate, entry.config) != nil {
		return nil, ErrAppInspectionChanged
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
		if pending.appInspection != nil {
			retained += pending.appInspection.RetainedBytes()
		}
	}
	if retained+proof.RetainedBytes() > 64<<20 {
		return nil, errors.New("finish or discard existing application reviews before creating another")
	}
	registered := &planEntry{plan: plan, appInspection: proof, appInspectionConfig: configStamp, appPresence: entry.presence, appCandidate: entry.candidate, localOnly: true}
	a.plans[plan.ID] = registered
	registered.privateProofExpiry = time.AfterFunc(plan.Expires.Sub(a.Env.Now()), func() {
		a.mu.Lock()
		defer a.mu.Unlock()
		if a.plans[plan.ID] == registered && !registered.running {
			registered.retirePrivateProofs()
		}
	})
	return plan, nil
}

// The work lease/running flag are owned by Execute. Refresh only selected
// private scopes, preserving the reviewed selection and every operation receipt.
func (a *App) executeAppInspection(ctx context.Context, entry *planEntry, plan *clean.Plan, fn func(clean.Event)) (clean.Result, error) {
	if !a.Env.Now().Before(plan.Expires) {
		return clean.Result{}, clean.ErrExpired
	}
	if plan.NeedsApproval && !plan.Approved {
		return clean.Result{}, clean.ErrNeedsApproval
	}
	if a.appInspectionConfigStamp(a.reloadConfig()) != entry.appInspectionConfig {
		return clean.Result{}, fmt.Errorf("%w: cleanup settings changed", ErrAppInspectionChanged)
	}
	proof := entry.appInspection
	fresh, err := proof.Refresh(ctx)
	if err != nil {
		return clean.Result{}, fmt.Errorf("%w: %v", ErrAppInspectionChanged, err)
	}
	paths := proof.Paths()
	application, scopes, err := fresh.Selection(paths)
	if err != nil {
		return clean.Result{}, fmt.Errorf("%w: %v", ErrAppInspectionChanged, err)
	}
	cfg := a.reloadConfig()
	if a.appInspectionConfigStamp(cfg) != entry.appInspectionConfig {
		return clean.Result{}, fmt.Errorf("%w: cleanup settings changed", ErrAppInspectionChanged)
	}
	planner := &clean.Planner{Env: a.Env, Links: a.Links, Apps: []apps.App{application}, InspectionTrees: scopes, Protect: cfg.Clean.Protect, Roots: paths, AutoExecute: "never"}
	current, err := planner.PlanContext(ctx, clean.Request{App: application.Path, AppPaths: &paths, Source: plan.Source})
	if err != nil {
		return clean.Result{}, err
	}
	if len(current.Items) != len(plan.Items) {
		return clean.Result{}, fmt.Errorf("%w: the selected file list changed", ErrAppInspectionChanged)
	}
	for index, item := range current.Items {
		old := plan.Items[index]
		if item.Blocked != old.Blocked {
			reason := item.Blocked
			if reason == "" {
				reason = "the earlier restriction is no longer present; review the file again"
			}
			return clean.Result{}, fmt.Errorf("%w: %s: %s", ErrAppInspectionChanged, item.Path, reason)
		}
		if item.Path != old.Path || item.Dev != old.Dev || item.Ino != old.Ino || item.Bytes != old.Bytes ||
			item.Action.Kind != old.Action.Kind || item.Action.Unload != old.Action.Unload {
			return clean.Result{}, fmt.Errorf("%w: selected file identity, size or action changed", ErrAppInspectionChanged)
		}
	}
	ex := &clean.Executor{Env: a.Env, Log: a.OpLog(), Trash: clean.NewTrasher(a.Env), Links: a.Links, Guard: clean.Guard{Home: a.Env.Home(), Roots: paths, Protect: cfg.Clean.Protect, Keep: clean.OwnDirs(a.Env)}}
	res, err := ex.Execute(ctx, plan, fn)
	if errors.Is(err, clean.ErrNeedsApproval) || errors.Is(err, clean.ErrExpired) {
		return res, err
	}
	a.mu.Lock()
	entry.ran = true
	entry.retirePrivateProofs()
	for _, inspection := range a.appInspections {
		if inspection.result != nil {
			inspection.result = nil
			inspection.bytes = 0
			inspection.state.State = "expired"
			if inspection.expiry != nil {
				inspection.expiry.Stop()
				inspection.expiry = nil
			}
		}
	}
	a.mu.Unlock()
	// A compatible saved scan is refreshed when available. A private app
	// cleanup never creates/replaces a global scan just to obtain provenance.
	if last, lerr := a.refreshWorkSnapshot(); lerr == nil {
		compatible := slices.ContainsFunc(res.Ops, func(op clean.Op) bool {
			return op.Result == "done" && within(a.Links.Real(op.Path), last.Tree.RootPath())
		})
		if compatible {
			if uerr := a.afterClean(last, res); uerr != nil {
				err = errors.Join(err, fmt.Errorf("the disk view could not be refreshed after the application action: %w", uerr))
			}
		}
	} else if !errors.Is(lerr, ErrNeverScanned) || fileNow(a.statePath("last.json")) != nil {
		err = errors.Join(err, fmt.Errorf("the saved disk view could not be read after the application action: %w", lerr))
	}
	return res, err
}

// Called under a.mu: a private review never falls back to ordinary scan
// execution after releasing its proof.
func (entry *planEntry) retirePrivateProofs() {
	if entry.folderDuplicates != nil {
		entry.plan.ReleaseFolderProof()
		entry.folderDuplicates = nil
	}
	entry.folderOwner = nil
	if entry.appInspection != nil {
		entry.plan.ReleaseAppInspectionProofs()
	}
	entry.appInspection = nil
	entry.appPresence = nil
	entry.appCandidate = ""
	if entry.privateProofExpiry != nil {
		entry.privateProofExpiry.Stop()
		entry.privateProofExpiry = nil
	}
}
