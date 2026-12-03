package server

import (
	"context"
	"errors"
	"net/http"
	"slices"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func (s *Server) cleanRoutes() {
	s.local("GET /api/v1/reviews", func(http.ResponseWriter, *http.Request) (any, error) {
		return api.ReviewsResponse{Reviews: s.app.Reviews()}, nil
	})
	s.local("GET /api/v1/reviews/{id}", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		p, err := s.app.Review(r.PathValue("id"))
		return p, planError(err)
	})
	s.local("POST /api/v1/plans/{id}/discard", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		if err := s.app.DiscardPlan(r.PathValue("id")); err != nil {
			return nil, planError(err)
		}
		s.Notify(api.EventPlansChanged, nil)
		return nil, nil
	})
	s.api("POST /api/v1/plans", s.makePlan)
	s.api("GET /api/v1/plans", func(http.ResponseWriter, *http.Request) (any, error) {
		return api.PendingPlans{Plans: s.app.Pending()}, nil
	})
	s.api("GET /api/v1/plans/{id}", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		if err := s.localPlanOwner(r); err != nil {
			return nil, err
		}
		p, err := s.app.GetPlan(r.PathValue("id"))
		return p, planError(err)
	})
	s.api("POST /api/v1/plans/{id}/approve", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		if err := s.localPlanOwner(r); err != nil {
			return nil, err
		}
		p, err := s.app.ApproveContext(r.Context(), r.PathValue("id"))
		if err == nil || errors.Is(err, clean.ErrDuplicateResultChanged) || errors.Is(err, app.ErrFolderDuplicatesChanged) {
			s.Notify(api.EventPlansChanged, nil)
		}
		return p, planError(err)
	})
	s.api("POST /api/v1/plans/{id}/execute", s.execute)
	s.api("GET /api/v1/ops", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		ops, err := s.app.Ops(intParam(r, "limit", 200, 1, 5000))
		return api.OpsResponse{Ops: ops}, err
	})
	s.api("GET /api/v1/ops/page", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		page, err := s.app.OpsPage(r.Context(), r.URL.Query().Get("cursor"), intParam(r, "limit", 250, 1, 500))
		if errors.Is(err, clean.ErrHistoryCursor) {
			return nil, coded(http.StatusConflict, "history-changed", err.Error())
		}
		return page, err
	})
	s.local("GET /api/v1/ops/duplicate-review", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		locations, err := s.app.OpLog().DuplicateReviewLocations(r.URL.Query().Get("plan"))
		if errors.Is(err, clean.ErrDuplicateReviewLocations) {
			return nil, coded(http.StatusNotFound, "no-duplicate-review-locations", err.Error())
		}
		if err != nil {
			return nil, coded(http.StatusInternalServerError, "duplicate-review-locations-unavailable", "the retained locations record could not be read")
		}
		return locations, nil
	})
	s.local("GET /api/v1/ops/{id}/configuration-references", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		ctx, cancel := context.WithTimeout(r.Context(), 3*time.Second)
		defer cancel()
		references, err := s.app.AppConfigurationReferences(ctx, r.PathValue("id"))
		switch {
		case errors.Is(err, app.ErrAppConfigurationRecord):
			return nil, coded(http.StatusNotFound, "app-removal-record-unavailable", err.Error())
		case errors.Is(err, app.ErrAppConfigurationReturned):
			return nil, coded(http.StatusConflict, "app-location-in-use", err.Error())
		case err != nil:
			return nil, coded(http.StatusServiceUnavailable, "configuration-check-unavailable", "the settings could not be checked")
		default:
			return references, nil
		}
	})
	s.api("POST /api/v1/ops/{id}/undo", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		if err := s.app.Undo(r.PathValue("id")); err != nil {
			var attention *app.RestoreAttentionError
			if errors.As(err, &attention) {
				s.Notify(api.EventFindingsChanged, nil)
				return api.RestoreFailure{Error: err.Error(), Code: "restore-incomplete", Result: attention.Result}, coded(http.StatusInternalServerError, "restore-incomplete", err.Error())
			}
			if operationUnavailable(err) {
				return nil, err
			}
			return nil, badRequest(err.Error())
		}
		s.Notify(api.EventFindingsChanged, nil)
		return nil, nil
	})
	s.api("GET /api/v1/presets", func(http.ResponseWriter, *http.Request) (any, error) { return s.app.Presets(), nil })
	s.api("GET /api/v1/notes", func(http.ResponseWriter, *http.Request) (any, error) { return s.app.Notes(), nil })
	s.api("POST /api/v1/notes", func(_ http.ResponseWriter, r *http.Request) (any, error) {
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
	s.api("GET /api/v1/ignores", func(http.ResponseWriter, *http.Request) (any, error) { return s.app.Ignores(), nil })
	s.api("POST /api/v1/ignores", func(_ http.ResponseWriter, r *http.Request) (any, error) {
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
	s.api("DELETE /api/v1/ignores/{id}", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		if err := s.app.Unignore(r.PathValue("id")); err != nil {
			return nil, err
		}
		s.Notify(api.EventFindingsChanged, nil)
		return s.app.Ignores(), nil
	})
}

func planError(err error) error {
	switch {
	case errors.Is(err, walk.ErrScanRootAccessDenied):
		return coded(http.StatusConflict, "scan-location-access-denied", "Access to the reviewed location was denied.")
	case errors.Is(err, walk.ErrScanRootChanged):
		return pathError(err)
	case errors.Is(err, app.ErrReviewItemUnavailable):
		return coded(http.StatusConflict, "review-item-unavailable", err.Error())
	case errors.Is(err, app.ErrReviewCloudRegistration), errors.Is(err, app.ErrReviewSyncScope), errors.Is(err, app.ErrReviewDirectoryChanged), errors.Is(err, app.ErrReviewOnlineOnly):
		return coded(http.StatusConflict, "scan-location-protected", err.Error())
	case errors.Is(err, app.ErrProtectionBusy):
		return coded(http.StatusConflict, "cleanup-protection-busy", err.Error())
	case errors.Is(err, app.ErrNoFolderSearch):
		return coded(http.StatusGone, "folder-search-expired", err.Error())
	case errors.Is(err, app.ErrFolderDuplicatesChanged):
		return coded(http.StatusConflict, "folder-duplicates-changed", err.Error())
	case errors.Is(err, clean.ErrDuplicateResultChanged):
		return coded(http.StatusConflict, "duplicates-changed", err.Error())
	case errors.Is(err, app.ErrNoAppInspection):
		return coded(http.StatusGone, "app-inspection-expired", err.Error())
	case errors.Is(err, app.ErrAppInspectionChanged):
		return coded(http.StatusConflict, "app-inspection-changed", err.Error())
	case errors.Is(err, app.ErrNoPlan):
		return coded(http.StatusNotFound, "no-plan", err.Error())
	case errors.Is(err, app.ErrPlanRunning):
		return coded(http.StatusConflict, "plan-running", err.Error())
	case errors.Is(err, app.ErrPlanFinished):
		return coded(http.StatusConflict, "plan-finished", err.Error())
	case errors.Is(err, clean.ErrNeedsApproval):
		return coded(http.StatusConflict, "needs-approval", err.Error())
	case errors.Is(err, clean.ErrExpired):
		return coded(http.StatusGone, "plan-expired", err.Error())
	case errors.Is(err, clean.ErrEmptyPlan):
		return badRequest(err.Error())
	}
	return err
}

func (s *Server) makePlan(_ http.ResponseWriter, r *http.Request) (any, error) {
	var req api.PlanRequest
	if err := decode(r, &req); err != nil {
		return nil, err
	}
	if (req.AppInspection != "" || req.FolderSearch != "") && !s.master(r) {
		return nil, coded(http.StatusForbidden, "local-only", "private inspections require ebb on this machine")
	}
	if req.Source == "" {
		req.Source = "ui"
	}
	p, err := s.app.PlanContext(r.Context(), req)
	if errors.Is(err, app.ErrFindingScanChanged) {
		return nil, coded(http.StatusConflict, "finding-scan-changed", err.Error())
	}
	if errors.Is(err, app.ErrPathScanChanged) {
		return nil, coded(http.StatusConflict, "path-scan-changed", err.Error())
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
func (s *Server) execute(_ http.ResponseWriter, r *http.Request) (any, error) {
	if err := s.localPlanOwner(r); err != nil {
		return nil, err
	}
	started := false
	res, err := s.app.Execute(r.Context(), r.PathValue("id"), func(e clean.Event) {
		if !started {
			started = true
			s.Notify(api.EventPlansChanged, nil)
		}
		s.Notify(api.EventPlanProgress, e)
	})
	if err != nil && (res.PlanID == "" || errors.Is(err, clean.ErrNeedsApproval) || errors.Is(err, clean.ErrExpired)) {
		if errors.Is(err, app.ErrAppInspectionChanged) && r.Context().Err() == nil {
			s.Notify(api.EventPlansChanged, nil)
		}
		return nil, planError(err)
	}
	s.Notify(api.EventPlanDone, planDoneNotice(res))
	s.Notify(api.EventFindingsChanged, nil)
	s.Notify(api.EventPlansChanged, nil)
	if err != nil {
		return api.PlanExecutionFailure{Error: err.Error(), Code: "cleanup-incomplete", Result: res}, coded(http.StatusInternalServerError, "cleanup-incomplete", err.Error())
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

func (s *Server) localPlanOwner(r *http.Request) error {
	if !s.master(r) && s.app.PlanNeedsLocalOwner(r.PathValue("id")) {
		return coded(http.StatusForbidden, "local-only", "private inspection reviews require ebb on this machine")
	}
	return nil
}
