package server

import (
	"context"
	"errors"
	"slices"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func (s *Server) cleanRoutes() {
	s.private("GET /api/v1/reviews", func(*request) (any, error) {
		return api.ReviewsResponse{Reviews: s.app.Reviews()}, nil
	})
	s.private("GET /api/v1/reviews/{id}", func(r *request) (any, error) {
		p, err := s.app.Review(r.value("id"))
		return p, planError(err)
	})
	s.private("POST /api/v1/plans/{id}/discard", func(r *request) (any, error) {
		if err := s.app.DiscardPlan(r.value("id")); err != nil {
			return nil, planError(err)
		}
		s.Notify(api.EventPlansChanged, nil)
		return nil, nil
	})
	s.operation("POST /api/v1/plans", s.makePlan)
	s.operation("GET /api/v1/plans", func(*request) (any, error) {
		return api.PendingPlans{Plans: s.app.Pending()}, nil
	})
	s.operation("GET /api/v1/plans/{id}", func(r *request) (any, error) {
		if err := s.localPlanOwner(r); err != nil {
			return nil, err
		}
		p, err := s.app.GetPlan(r.value("id"))
		return p, planError(err)
	})
	s.operation("POST /api/v1/plans/{id}/approve", func(r *request) (any, error) {
		if err := s.localPlanOwner(r); err != nil {
			return nil, err
		}
		p, err := s.app.ApproveContext(r.ctx, r.value("id"))
		if err == nil || errors.Is(err, clean.ErrDuplicateResultChanged) || errors.Is(err, app.ErrFolderDuplicatesChanged) {
			s.Notify(api.EventPlansChanged, nil)
		}
		return p, planError(err)
	})
	s.operation("POST /api/v1/plans/{id}/execute", s.execute)
	s.operation("GET /api/v1/ops", func(r *request) (any, error) {
		ops, err := s.app.Ops(intParam(r, "limit", 200, 1, 5000))
		return api.OpsResponse{Ops: ops}, err
	})
	s.operation("GET /api/v1/ops/page", func(r *request) (any, error) {
		page, err := s.app.OpsPage(r.ctx, r.query.Get("cursor"), intParam(r, "limit", 250, 1, 500))
		if errors.Is(err, clean.ErrHistoryCursor) {
			return nil, coded(statusConflict, "history-changed", err.Error())
		}
		return page, err
	})
	s.private("GET /api/v1/ops/duplicate-review", func(r *request) (any, error) {
		locations, err := s.app.OpLog().DuplicateReviewLocations(r.query.Get("plan"))
		if errors.Is(err, clean.ErrDuplicateReviewLocations) {
			return nil, coded(statusNotFound, "no-duplicate-review-locations", err.Error())
		}
		if err != nil {
			return nil, coded(statusInternalServerError, "duplicate-review-locations-unavailable", "the retained locations record could not be read")
		}
		return locations, nil
	})
	s.private("GET /api/v1/ops/{id}/configuration-references", func(r *request) (any, error) {
		ctx, cancel := context.WithTimeout(r.ctx, 3*time.Second)
		defer cancel()
		references, err := s.app.AppConfigurationReferences(ctx, r.value("id"))
		switch {
		case errors.Is(err, app.ErrAppConfigurationRecord):
			return nil, coded(statusNotFound, "app-removal-record-unavailable", err.Error())
		case errors.Is(err, app.ErrAppConfigurationReturned):
			return nil, coded(statusConflict, "app-location-in-use", err.Error())
		case err != nil:
			return nil, coded(statusServiceUnavailable, "configuration-check-unavailable", "the settings could not be checked")
		default:
			return references, nil
		}
	})
	s.operation("POST /api/v1/ops/{id}/undo", func(r *request) (any, error) {
		return s.restoreResult(s.app.Undo(r.value("id")))
	})
	s.private("POST /api/v1/ops/{id}/restore-reviewed", func(r *request) (any, error) {
		var expected clean.Op
		if err := decode(r, &expected); err != nil {
			return nil, err
		}
		if expected.ID != r.value("id") {
			return nil, badRequest("cleanup record does not match the requested item")
		}
		return s.restoreResult(s.app.UndoReviewed(expected))
	})
	s.operation("GET /api/v1/presets", func(*request) (any, error) { return s.app.Presets(), nil })
	s.operation("GET /api/v1/notes", func(*request) (any, error) { return s.app.Notes(), nil })
	s.operation("POST /api/v1/notes", func(r *request) (any, error) {
		var req api.NoteRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		if err := s.app.SetNote(req.Key, req.Text); err != nil {
			if errors.Is(err, app.ErrBadNote) {
				return nil, badRequest(err.Error())
			}
			return nil, err
		}
		return s.app.Notes(), nil
	})
	s.operation("GET /api/v1/ignores", func(*request) (any, error) { return s.app.Ignores(), nil })
	s.operation("POST /api/v1/ignores", func(r *request) (any, error) {
		var req api.IgnoreRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		if err := s.app.Ignore(req.FindingID); err != nil {
			return nil, err
		}
		s.Notify(api.EventFindingsChanged, nil)
		return s.app.Ignores(), nil
	})
	s.operation("DELETE /api/v1/ignores/{id}", func(r *request) (any, error) {
		if err := s.app.Unignore(r.value("id")); err != nil {
			return nil, err
		}
		s.Notify(api.EventFindingsChanged, nil)
		return s.app.Ignores(), nil
	})
}

func planError(err error) error {
	switch {
	case errors.Is(err, walk.ErrScanRootAccessDenied):
		return coded(statusConflict, "scan-location-access-denied", "Access to the reviewed location was denied.")
	case errors.Is(err, walk.ErrScanRootChanged):
		return pathError(err)
	case errors.Is(err, app.ErrReviewItemUnavailable):
		return coded(statusConflict, "review-item-unavailable", err.Error())
	case errors.Is(err, app.ErrReviewCloudRegistration), errors.Is(err, app.ErrReviewSyncScope), errors.Is(err, app.ErrReviewDirectoryChanged), errors.Is(err, app.ErrReviewOnlineOnly):
		return coded(statusConflict, "scan-location-protected", err.Error())
	case errors.Is(err, app.ErrProtectionBusy):
		return coded(statusConflict, "cleanup-protection-busy", err.Error())
	case errors.Is(err, app.ErrNoFolderSearch):
		return coded(statusGone, "folder-search-expired", err.Error())
	case errors.Is(err, app.ErrFolderDuplicatesChanged):
		return coded(statusConflict, "folder-duplicates-changed", err.Error())
	case errors.Is(err, clean.ErrDuplicateResultChanged):
		return coded(statusConflict, "duplicates-changed", err.Error())
	case errors.Is(err, app.ErrNoAppInspection):
		return coded(statusGone, "app-inspection-expired", err.Error())
	case errors.Is(err, app.ErrAppInspectionChanged):
		return coded(statusConflict, "app-inspection-changed", err.Error())
	case errors.Is(err, app.ErrNoPlan):
		return coded(statusNotFound, "no-plan", err.Error())
	case errors.Is(err, app.ErrPlanRunning):
		return coded(statusConflict, "plan-running", err.Error())
	case errors.Is(err, app.ErrPlanFinished):
		return coded(statusConflict, "plan-finished", err.Error())
	case errors.Is(err, clean.ErrNeedsApproval):
		return coded(statusConflict, "needs-approval", err.Error())
	case errors.Is(err, clean.ErrExpired):
		return coded(statusGone, "plan-expired", err.Error())
	case errors.Is(err, clean.ErrEmptyPlan):
		return badRequest(err.Error())
	}
	return err
}

func (s *Server) makePlan(r *request) (any, error) {
	var req api.PlanRequest
	if err := decode(r, &req); err != nil {
		return nil, err
	}
	if (req.AppInspection != "" || req.FolderSearch != "") && !r.local {
		return nil, coded(statusForbidden, "local-only", "private inspections require ebb on this machine")
	}
	if req.Source == "" {
		req.Source = "ui"
	}
	p, err := s.app.PlanContext(r.ctx, req)
	if errors.Is(err, app.ErrFindingScanChanged) {
		return nil, coded(statusConflict, "finding-scan-changed", err.Error())
	}
	if errors.Is(err, app.ErrPathScanChanged) {
		return nil, coded(statusConflict, "path-scan-changed", err.Error())
	}
	if errors.Is(err, walk.ErrScanRootChanged) || errors.Is(err, app.ErrReviewCloudRegistration) || errors.Is(err, app.ErrReviewSyncScope) || errors.Is(err, app.ErrReviewDirectoryChanged) || errors.Is(err, app.ErrReviewOnlineOnly) || errors.Is(err, app.ErrReviewItemUnavailable) || errors.Is(err, app.ErrNoAppInspection) || errors.Is(err, app.ErrAppInspectionChanged) || errors.Is(err, app.ErrNoFolderSearch) || errors.Is(err, app.ErrFolderDuplicatesChanged) || errors.Is(err, clean.ErrDuplicateResultChanged) {
		return nil, planError(err)
	}
	if err != nil && !errors.Is(err, app.ErrNeverScanned) {
		if operationUnavailable(err) {
			return nil, err
		}
		return nil, badRequest(err.Error())
	}
	if err == nil {
		s.Notify(api.EventPlansChanged, nil)
	}
	return p, err
}

func operationUnavailable(err error) bool {
	return errors.Is(err, app.ErrShuttingDown) || errors.Is(err, app.ErrHandoffPreparing) || errors.Is(err, app.ErrWorkBusy) || errors.Is(err, app.ErrServiceChanging)
}

// execute runs a plan and streams each item over the event stream; the
// response carries the result once everything ran.
func (s *Server) execute(r *request) (any, error) {
	if err := s.localPlanOwner(r); err != nil {
		return nil, err
	}
	started := false
	res, err := s.app.Execute(r.ctx, r.value("id"), func(e clean.Event) {
		if !started {
			started = true
			s.Notify(api.EventPlansChanged, nil)
		}
		s.Notify(api.EventPlanProgress, e)
	})
	if err != nil && (res.PlanID == "" || errors.Is(err, clean.ErrNeedsApproval) || errors.Is(err, clean.ErrExpired)) {
		if errors.Is(err, app.ErrAppInspectionChanged) && r.ctx.Err() == nil {
			s.Notify(api.EventPlansChanged, nil)
		}
		return nil, planError(err)
	}
	s.Notify(api.EventPlanDone, planDoneNotice(res))
	s.Notify(api.EventFindingsChanged, nil)
	s.Notify(api.EventPlansChanged, nil)
	if err != nil {
		return api.PlanExecutionFailure{Error: err.Error(), Code: "cleanup-incomplete", Result: res}, coded(statusInternalServerError, "cleanup-incomplete", err.Error())
	}
	return res, planError(err)
}

// The response to Execute carries item detail. Keep the completion
// notification the same size and shape as before Trash outcomes.
func planDoneNotice(result clean.Result) clean.Result {
	result.Ops = slices.Clone(result.Ops)
	for i := range result.Ops {
		result.Ops[i].TrashOutcome = nil
	}
	return result
}

func (s *Server) localPlanOwner(r *request) error {
	if !r.local && s.app.PlanNeedsLocalOwner(r.value("id")) {
		return coded(statusForbidden, "local-only", "private inspection reviews require ebb on this machine")
	}
	return nil
}

func (s *Server) restoreResult(err error) (any, error) {
	if errors.Is(err, clean.ErrReceiptChanged) {
		return nil, coded(statusConflict, "history-changed", err.Error())
	}
	if err != nil {
		var attention *app.RestoreAttentionError
		if errors.As(err, &attention) {
			s.Notify(api.EventFindingsChanged, nil)
			return api.RestoreFailure{Error: err.Error(), Code: "restore-incomplete", Result: attention.Result}, coded(statusInternalServerError, "restore-incomplete", err.Error())
		}
		// A busy engine blocks the whole batch. A bad request only skips one item.
		if operationUnavailable(err) || errors.Is(err, app.ErrScanRunning) ||
			errors.Is(err, app.ErrCleaning) || errors.Is(err, app.ErrSearching) {
			return nil, err
		}
		return nil, badRequest(err.Error())
	}
	s.Notify(api.EventFindingsChanged, nil)
	return nil, nil
}
