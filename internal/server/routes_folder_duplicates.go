package server

import (
	"errors"
	"net/http"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/dupes"
)

func folderSearchError(err error) error {
	switch {
	case errors.Is(err, app.ErrNoFolderSearch):
		return coded(http.StatusGone, "folder-search-expired", err.Error())
	case errors.Is(err, app.ErrFolderSearchRequest), errors.Is(err, dupes.ErrInvalidScope), errors.Is(err, dupes.ErrExcludedScope):
		return coded(http.StatusBadRequest, "invalid-folder-search", err.Error())
	default:
		return err
	}
}

func (s *Server) folderDuplicatesRoutes() {
	// These live private inventories may include folders outside the paired
	// client's saved scan. Neither paths nor results enter the shared SSE feed.
	s.local("POST /api/v1/duplicates/folders", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		var req api.FolderDuplicatesRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		out, err := s.app.StartFolderDuplicatesContext(r.Context(), req, nil, nil)
		if err != nil {
			return nil, folderSearchError(err)
		}
		return accepted{out}, nil
	})
	s.local("GET /api/v1/duplicates/folders/{id}", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		out, err := s.app.FolderDuplicates(r.Context(), r.PathValue("id"), r.URL.Query().Get("wait") == "1")
		return out, folderSearchError(err)
	})
	s.local("DELETE /api/v1/duplicates/folders/{id}", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		out, err := s.app.CancelFolderDuplicates(r.Context(), r.PathValue("id"))
		return out, folderSearchError(err)
	})
}
