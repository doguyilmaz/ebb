package server

import (
	"errors"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
)

func (s *Server) appInspectionRoutes() {
	s.private("POST /api/v1/apps/catalogue", func(r *request) (any, error) {
		var req api.AppCatalogueRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		out, err := s.app.AppCatalogue(r.ctx, req.Paths)
		if err != nil && !operationUnavailable(err) {
			return nil, badRequest(err.Error())
		}
		return out, err
	})
	s.private("POST /api/v1/apps/inspections", func(r *request) (any, error) {
		var req api.AppInspectionRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		// The shared stream also serves paired clients. Private path/progress
		// details stay behind the local-owner inspection endpoint.
		state, err := s.app.StartAppInspectionContext(r.ctx, req, nil, func(api.AppInspectionState) { s.Notify(api.EventAppInspectionChanged, nil) })
		if err != nil {
			if req.Presence != nil {
				return nil, appPresenceError(err)
			}
			if operationUnavailable(err) {
				return nil, err
			}
			return nil, badRequest(err.Error())
		}
		return accepted{state}, nil
	})
	s.private("GET /api/v1/apps/inspections/{id}", func(r *request) (any, error) {
		out, err := s.app.AppInspection(r.ctx, r.value("id"), r.query.Get("wait") == "1")
		if errors.Is(err, app.ErrNoAppInspection) {
			return nil, coded(statusGone, "app-inspection-expired", err.Error())
		}
		return out, err
	})
	s.private("DELETE /api/v1/apps/inspections/{id}", func(r *request) (any, error) {
		out, err := s.app.CancelAppInspection(r.ctx, r.value("id"))
		if errors.Is(err, app.ErrNoAppInspection) {
			return nil, coded(statusGone, "app-inspection-expired", err.Error())
		}
		return out, err
	})
}
