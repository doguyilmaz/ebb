package server

import (
	"errors"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/dupes"
)

func folderSearchError(err error) error {
	switch {
	case errors.Is(err, app.ErrNoFolderSearch):
		return coded(statusGone, "folder-search-expired", err.Error())
	case errors.Is(err, app.ErrFolderSearchRequest), errors.Is(err, dupes.ErrInvalidScope), errors.Is(err, dupes.ErrExcludedScope):
		return coded(statusBadRequest, "invalid-folder-search", err.Error())
	default:
		return err
	}
}

func (s *Server) folderDuplicatesRoutes() {
	// These live private inventories may include folders outside the paired
	// client's saved scan. Neither paths nor results enter the shared SSE feed.
	s.private("POST /api/v1/duplicates/folders", func(r *request) (any, error) {
		var req api.FolderDuplicatesRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		out, err := s.app.StartFolderDuplicatesContext(r.ctx, req, nil, nil)
		if err != nil {
			return nil, folderSearchError(err)
		}
		return accepted{out}, nil
	})
	s.private("GET /api/v1/duplicates/folders/{id}", func(r *request) (any, error) {
		out, err := s.app.FolderDuplicates(r.ctx, r.value("id"), r.query.Get("wait") == "1")
		return out, folderSearchError(err)
	})
	s.private("DELETE /api/v1/duplicates/folders/{id}", func(r *request) (any, error) {
		out, err := s.app.CancelFolderDuplicates(r.ctx, r.value("id"))
		return out, folderSearchError(err)
	})
}
