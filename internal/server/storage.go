package server

import (
	"net/http"
	"strings"

	"github.com/doguyilmaz/ebb/internal/storage"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func (s *Server) storageLocations(_ http.ResponseWriter, r *http.Request) (any, error) {
	return storage.Discover(r.Context(), s.app.Env.Home())
}

func (s *Server) storageSelection(_ http.ResponseWriter, r *http.Request) (any, error) {
	var req struct {
		Path                   string `json:"path"`
		ExpectedObjectIdentity string `json:"expectedObjectIdentity,omitempty"`
	}
	if err := decode(r, &req); err != nil {
		return nil, err
	}
	identity, err := walk.CaptureScanRootIdentity(r.Context(), req.Path)
	if err != nil {
		return nil, coded(http.StatusConflict, "scan-location-unavailable", "this location could not be bound for scanning; check its availability and choose it again")
	}
	// Bind a catalog folder observation to the same descriptor observation,
	// rather than recapturing a replacement between catalog refresh and intake.
	parts := strings.Split(identity, ":")
	if req.ExpectedObjectIdentity != "" && (len(parts) != 5 || parts[0] != "mac1" || parts[1]+":"+parts[2] != req.ExpectedObjectIdentity) {
		return nil, coded(http.StatusConflict, "scan-location-changed", "this folder changed after it was listed; refresh and choose it again")
	}
	return struct {
		Path           string `json:"path"`
		Identity       string `json:"identity"`
		ObjectIdentity string `json:"objectIdentity"`
	}{req.Path, identity, parts[1] + ":" + parts[2]}, nil
}
