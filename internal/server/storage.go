package server

import (
	"net/http"

	"github.com/doguyilmaz/ebb/internal/storage"
)

func (s *Server) storageLocations(_ http.ResponseWriter, r *http.Request) (any, error) {
	return storage.Discover(r.Context(), s.app.Env.Home())
}
