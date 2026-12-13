package server

import (
	"errors"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/dupes"
)

func (s *Server) dupesRoutes() {
	s.folderDuplicatesRoutes()
	s.imageCatalogRoutes()
	s.operation("GET /api/v1/duplicates", func(*request) (any, error) { return s.app.Duplicates(), nil })
	s.operation("GET /api/v1/duplicates/current", func(*request) (any, error) { return s.app.DuplicateActivity(), nil })
	s.operation("POST /api/v1/duplicates", func(r *request) (any, error) {
		var req api.DuplicatesRequest
		if r.length != 0 {
			if err := decode(r, &req); err != nil {
				return nil, err
			}
		}
		start := func(progress func(dupes.Progress), done func(*dupes.Result, error)) error {
			if req.ReferencePath != "" {
				return s.app.StartDuplicatesForFile(req.Path, req.ReferencePath, progress, done)
			}
			return s.app.StartDuplicates(req.Path, req.MinSize, progress, done)
		}
		err := start(
			func(p dupes.Progress) {
				s.Notify(api.EventDupesProgress, p)
			},
			func(_ *dupes.Result, err error) {
				msg := ""
				if err != nil {
					msg = err.Error()
				}
				s.Notify(api.EventDupesDone, map[string]any{"error": msg})
			})
		if errors.Is(err, app.ErrOutsideRoot) || errors.Is(err, app.ErrNotInScan) {
			return nil, coded(statusBadRequest, "outside-root", err.Error())
		}
		if errors.Is(err, dupes.ErrReferenceUnavailable) {
			return nil, coded(statusBadRequest, "invalid-reference", err.Error())
		}
		if errors.Is(err, dupes.ErrExcludedScope) || errors.Is(err, dupes.ErrInvalidScope) {
			return nil, coded(statusBadRequest, "invalid-duplicate-scope", err.Error())
		}
		if err != nil {
			return nil, pathError(err)
		}
		return accepted{s.app.Duplicates()}, nil
	})
	s.operation("DELETE /api/v1/duplicates/current", func(*request) (any, error) {
		if !s.app.StopDuplicates() {
			return nil, coded(statusConflict, "no-search", "no duplicate search is running")
		}
		return accepted{s.app.Duplicates()}, nil
	})
}
