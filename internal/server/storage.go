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

func (s *Server) storageDisks(_ http.ResponseWriter, r *http.Request) (any, error) {
	return storage.DiscoverDisks(r.Context())
}

func (s *Server) storageSelection(_ http.ResponseWriter, r *http.Request) (any, error) {
	var req struct {
		Path                   string `json:"path"`
		ExpectedObjectIdentity string `json:"expectedObjectIdentity,omitempty"`
		ExpectedRootIdentity   string `json:"expectedRootIdentity,omitempty"`
	}
	if err := decode(r, &req); err != nil {
		return nil, err
	}
	identity, err := walk.CaptureScanRootIdentity(r.Context(), req.Path)
	if err != nil {
		return nil, coded(http.StatusConflict, "scan-location-unavailable", "this location could not be bound for scanning; check its availability and choose it again")
	}
	// Match the catalog observation before passing the captured identity on to
	// scan admission. The identity is from the same descriptor in both checks.
	parts := strings.Split(identity, ":")
	if (req.ExpectedRootIdentity != "" && req.ExpectedRootIdentity != identity) ||
		(req.ExpectedObjectIdentity != "" && (len(parts) != 5 || parts[0] != "mac1" || parts[1]+":"+parts[2] != req.ExpectedObjectIdentity)) {
		return nil, coded(http.StatusConflict, "scan-location-changed", "this location changed after it was listed; refresh and choose it again")
	}
	return struct {
		Path           string `json:"path"`
		Identity       string `json:"identity"`
		ObjectIdentity string `json:"objectIdentity"`
	}{req.Path, identity, parts[1] + ":" + parts[2]}, nil
}
