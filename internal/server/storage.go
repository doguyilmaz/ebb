package server

import (
	"net/http"

	"github.com/doguyilmaz/ebb/internal/storage"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func (s *Server) storageLocations(_ http.ResponseWriter, r *http.Request) (any, error) {
	return storage.Discover(r.Context(), s.app.Env.Home())
}

func (s *Server) storageSelection(_ http.ResponseWriter, r *http.Request) (any, error) {
	var req struct {
		Path string `json:"path"`
	}
	if err := decode(r, &req); err != nil {
		return nil, err
	}
	identity, err := walk.CaptureScanRootIdentity(r.Context(), req.Path)
	if err != nil {
		return nil, coded(http.StatusConflict, "scan-location-unavailable", "this location could not be bound for scanning; check its availability and choose it again")
	}
	return struct {
		Path     string `json:"path"`
		Identity string `json:"identity"`
	}{req.Path, identity}, nil
}
