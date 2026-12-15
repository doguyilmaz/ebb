package server

import (
	"errors"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/apps"
)

func appPresenceError(err error) error {
	switch {
	case err == nil:
		return nil
	case errors.Is(err, app.ErrNoAppPresence):
		return coded(statusGone, "app-observation-expired", err.Error())
	case errors.Is(err, apps.ErrPresenceCandidate):
		return coded(statusGone, "app-observation-candidate-expired", err.Error())
	case errors.Is(err, app.ErrAppPresenceChanged):
		return coded(statusConflict, "app-observation-changed", err.Error())
	case operationUnavailable(err):
		return err
	default:
		return badRequest(err.Error())
	}
}

func (s *Server) appPresenceRoutes() {
	s.private("POST /api/v1/apps/presence", func(r *request) (any, error) {
		var request api.AppPresenceRequest
		if err := decode(r, &request); err != nil {
			return nil, err
		}
		out, err := s.app.StartAppPresence(r.ctx, request)
		return out, appPresenceError(err)
	})
	s.private("GET /api/v1/apps/presence/{id}", func(r *request) (any, error) {
		out, err := s.app.AppPresence(r.value("id"), false)
		return out, appPresenceError(err)
	})
	s.private("POST /api/v1/apps/presence/{id}/keepalive", func(r *request) (any, error) {
		out, err := s.app.AppPresence(r.value("id"), true)
		return out, appPresenceError(err)
	})
	s.private("POST /api/v1/apps/presence/{id}/refresh", func(r *request) (any, error) {
		out, err := s.app.RefreshAppPresence(r.ctx, r.value("id"))
		return out, appPresenceError(err)
	})
	s.private("DELETE /api/v1/apps/presence/{id}/candidates/{candidate}", func(r *request) (any, error) {
		out, err := s.app.DismissAppPresence(r.value("id"), r.value("candidate"))
		return out, appPresenceError(err)
	})
	s.private("DELETE /api/v1/apps/presence/{id}", func(r *request) (any, error) {
		return nil, appPresenceError(s.app.StopAppPresence(r.value("id")))
	})
}
