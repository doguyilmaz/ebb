package server

import (
	"errors"
	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"net/http"
)

func (s *Server) appInspectionRoutes() {
	s.local("POST /api/v1/apps/catalogue", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		var req api.AppCatalogueRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		out, err := s.app.AppCatalogue(r.Context(), req.Paths)
		if err != nil && !operationUnavailable(err) {
			return nil, badRequest(err.Error())
		}
		return out, err
	})
	s.local("POST /api/v1/apps/inspections", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		var req api.AppInspectionRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		// The shared stream also serves paired clients. Private path/progress
		// details stay behind the local-owner inspection endpoint.
		state, err := s.app.StartAppInspectionContext(r.Context(), req, nil, func(api.AppInspectionState) { s.Notify(api.EventAppInspectionChanged, nil) })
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
	s.local("GET /api/v1/apps/inspections/{id}", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		out, err := s.app.AppInspection(r.Context(), r.PathValue("id"), r.URL.Query().Get("wait") == "1")
		if errors.Is(err, app.ErrNoAppInspection) {
			return nil, coded(http.StatusGone, "app-inspection-expired", err.Error())
		}
		return out, err
	})
	s.local("DELETE /api/v1/apps/inspections/{id}", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		out, err := s.app.CancelAppInspection(r.Context(), r.PathValue("id"))
		if errors.Is(err, app.ErrNoAppInspection) {
			return nil, coded(http.StatusGone, "app-inspection-expired", err.Error())
		}
		return out, err
	})
}
