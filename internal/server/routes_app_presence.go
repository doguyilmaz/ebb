package server

import (
	"errors"
	"net/http"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/apps"
)

func appPresenceError(err error) error {
	switch {
	case err == nil:
		return nil
	case errors.Is(err, app.ErrNoAppPresence):
		return coded(http.StatusGone, "app-observation-expired", err.Error())
	case errors.Is(err, apps.ErrPresenceCandidate):
		return coded(http.StatusGone, "app-observation-candidate-expired", err.Error())
	case errors.Is(err, app.ErrAppPresenceChanged):
		return coded(http.StatusConflict, "app-observation-changed", err.Error())
	case operationUnavailable(err):
		return err
	default:
		return badRequest(err.Error())
	}
}

func (s *Server) appPresenceRoutes() {
	s.local("POST /api/v1/apps/presence", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		var request api.AppPresenceRequest
		if err := decode(r, &request); err != nil {
			return nil, err
		}
		out, err := s.app.StartAppPresence(r.Context(), request)
		return out, appPresenceError(err)
	})
	s.local("GET /api/v1/apps/presence/{id}", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		out, err := s.app.AppPresence(r.PathValue("id"), false)
		return out, appPresenceError(err)
	})
	s.local("POST /api/v1/apps/presence/{id}/keepalive", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		out, err := s.app.AppPresence(r.PathValue("id"), true)
		return out, appPresenceError(err)
	})
	s.local("POST /api/v1/apps/presence/{id}/refresh", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		out, err := s.app.RefreshAppPresence(r.Context(), r.PathValue("id"))
		return out, appPresenceError(err)
	})
	s.local("DELETE /api/v1/apps/presence/{id}/candidates/{candidate}", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		out, err := s.app.DismissAppPresence(r.PathValue("id"), r.PathValue("candidate"))
		return out, appPresenceError(err)
	})
	s.local("DELETE /api/v1/apps/presence/{id}", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		return nil, appPresenceError(s.app.StopAppPresence(r.PathValue("id")))
	})
}
