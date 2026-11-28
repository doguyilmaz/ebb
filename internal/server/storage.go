package server

import (
	"errors"
	"net/http"
	"slices"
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
		ReportLocationReason   bool   `json:"reportLocationReason,omitempty"`
		AcceptRemountedRoot    bool   `json:"acceptRemountedRoot,omitempty"`
		RequireReadable        bool   `json:"requireReadable,omitempty"`
	}
	if err := decode(r, &req); err != nil {
		return nil, err
	}
	identity, err := walk.CaptureScanRootIdentity(r.Context(), req.Path)
	if err != nil {
		return nil, storageSelectionError(err, req.ReportLocationReason)
	}
	// Match the catalog observation before passing the captured identity on to
	// scan admission. The identity is from the same descriptor in both checks.
	parts := strings.Split(identity, ":")
	if len(parts) != 5 || parts[0] != "mac1" {
		return nil, storageSelectionError(walk.ErrScanRootNoVolumeID, req.ReportLocationReason)
	}
	object := parts[1] + ":" + parts[2]
	if req.ExpectedObjectIdentity != "" && req.ExpectedObjectIdentity != object {
		return nil, coded(http.StatusConflict, "scan-location-changed", "this location changed after it was listed; refresh and choose it again")
	}
	if req.ExpectedRootIdentity != "" && req.ExpectedRootIdentity != identity {
		previous := strings.Split(req.ExpectedRootIdentity, ":")
		// Matching durable fields can explain a reconnect. They cannot make
		// an earlier scan or review valid on the newly attached device.
		remounted := len(previous) == len(parts) && previous[0] == parts[0] && previous[1] != "" &&
			previous[1] != parts[1] && slices.Equal(previous[2:], parts[2:])
		if !remounted || !req.ReportLocationReason {
			return nil, coded(http.StatusConflict, "scan-location-changed", "this location changed after it was listed; refresh and choose it again")
		}
		if !req.AcceptRemountedRoot {
			return nil, coded(http.StatusConflict, "scan-location-remounted", "this location reconnected with a new device identity; scan it again")
		}
	}
	if req.RequireReadable {
		if err := walk.VerifyReadableScanRoot(r.Context(), req.Path, identity); err != nil {
			return nil, storageSelectionError(err, req.ReportLocationReason)
		}
	}
	return struct {
		Path           string `json:"path"`
		Identity       string `json:"identity"`
		ObjectIdentity string `json:"objectIdentity"`
		Readable       bool   `json:"readable,omitempty"`
	}{req.Path, identity, object, req.RequireReadable}, nil
}

func storageSelectionError(err error, reportReason bool) error {
	if reportReason {
		switch {
		case errors.Is(err, walk.ErrScanRootDataless):
			return coded(http.StatusConflict, "scan-location-online-only", "Download this folder in Finder before scanning it.")
		case errors.Is(err, walk.ErrScanRootNoVolumeID):
			return coded(http.StatusConflict, "scan-location-identity-unavailable", "This disk did not supply a verifiable identity. Choose another location.")
		case errors.Is(err, walk.ErrScanRootAccessDenied):
			return coded(http.StatusConflict, "scan-location-access-denied", "Access to this location was denied. Check its permissions before trying again.")
		}
	}
	return coded(http.StatusConflict, "scan-location-unavailable", "this location could not be bound for scanning; check its availability and choose it again")
}
