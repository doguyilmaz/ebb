package app

import (
	"cmp"
	"errors"
	"slices"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
)

var (
	ErrPlanRunning  = errors.New("this review is running; wait for its result")
	ErrPlanFinished = errors.New("this review has already run; see Removed files for its result")
)

func reviewOf(entry *planEntry) api.PlanReview {
	state := "review"
	if entry.plan.Approved {
		state = "approved"
	}
	if entry.running {
		state = "running"
	}
	return api.PlanReview{Plan: *entry.plan, State: state}
}

func (a *App) Reviews() []api.PlanReview {
	a.mu.Lock()
	defer a.mu.Unlock()
	out := []api.PlanReview{}
	for _, entry := range a.plans {
		if entry.appInspectionChanged || entry.duplicateReviewError != nil {
			continue
		}
		if !entry.running && entry.folderOwner != nil && a.folderReviewOwnerLocked(entry.folderOwner.state.ID, entry.folderOwner) != nil {
			continue
		}
		if entry.running || (!entry.ran && a.Env.Now().Before(entry.plan.Expires)) {
			out = append(out, reviewOf(entry))
		}
	}
	slices.SortFunc(out, func(x, y api.PlanReview) int {
		if order := x.Plan.Created.Compare(y.Plan.Created); order != 0 {
			return order
		}
		return cmp.Compare(x.Plan.ID, y.Plan.ID)
	})
	return out
}

func (a *App) Review(id string) (api.PlanReview, error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	entry, ok := a.plans[id]
	if !ok {
		return api.PlanReview{}, ErrNoPlan
	}
	if entry.running {
		return reviewOf(entry), nil
	}
	if entry.ran {
		return api.PlanReview{}, ErrPlanFinished
	}
	if entry.folderOwner != nil {
		if err := a.folderReviewOwnerLocked(entry.folderOwner.state.ID, entry.folderOwner); err != nil {
			return api.PlanReview{}, err
		}
	}
	if !a.Env.Now().Before(entry.plan.Expires) {
		return api.PlanReview{}, clean.ErrExpired
	}
	if entry.appInspectionChanged {
		return api.PlanReview{}, ErrAppInspectionChanged
	}
	return reviewOf(entry), nil
}

// DiscardPlan changes only the review. The same mutex as Execute claims its
// state, so it cannot remove an executor's ownership or touch any files.
func (a *App) DiscardPlan(id string) error {
	a.mu.Lock()
	defer a.mu.Unlock()
	entry, ok := a.plans[id]
	if !ok {
		return ErrNoPlan
	}
	if entry.running {
		return ErrPlanRunning
	}
	if entry.ran {
		return ErrPlanFinished
	}
	entry.retirePrivateProofs()
	delete(a.plans, id)
	return nil
}
