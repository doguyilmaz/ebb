package server

import (
	"errors"
	"strconv"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/dupes"
)

func imageCatalogError(err error) error {
	switch {
	case errors.Is(err, app.ErrNoImageCatalog):
		return coded(statusGone, "image-catalog-expired", err.Error())
	case errors.Is(err, app.ErrImageCatalogChanged):
		return coded(statusConflict, "image-catalog-changed", err.Error())
	case errors.Is(err, app.ErrImageCatalogRequest), errors.Is(err, app.ErrImageCatalogPage), errors.Is(err, app.ErrImageCatalogBatch), errors.Is(err, dupes.ErrInvalidScope), errors.Is(err, dupes.ErrExcludedScope):
		return coded(statusBadRequest, "invalid-image-catalog", err.Error())
	default:
		return err
	}
}

func (s *Server) imageCatalogRoutes() {
	// Local bearer only. Personal folder paths never enter the paired SSE feed.
	s.private("POST /api/v1/duplicates/images", func(r *request) (any, error) {
		var req api.ImageCatalogRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		out, err := s.app.StartImageCatalogContext(r.ctx, req, nil, nil)
		if err != nil {
			return nil, imageCatalogError(err)
		}
		return accepted{out}, nil
	})
	s.private("GET /api/v1/duplicates/images/{id}", func(r *request) (any, error) {
		out, err := s.app.ImageCatalog(r.ctx, r.value("id"), r.query.Get("wait") == "1")
		return out, imageCatalogError(err)
	})
	s.private("DELETE /api/v1/duplicates/images/{id}", func(r *request) (any, error) {
		out, err := s.app.CancelImageCatalog(r.ctx, r.value("id"))
		return out, imageCatalogError(err)
	})
	s.private("GET /api/v1/duplicates/images/{id}/entries", func(r *request) (any, error) {
		offset, limit := 0, 256
		var err error
		if raw := r.query.Get("offset"); raw != "" {
			offset, err = strconv.Atoi(raw)
			if err != nil {
				return nil, imageCatalogError(app.ErrImageCatalogPage)
			}
		}
		if raw := r.query.Get("limit"); raw != "" {
			limit, err = strconv.Atoi(raw)
			if err != nil {
				return nil, imageCatalogError(app.ErrImageCatalogPage)
			}
		}
		out, err := s.app.ImageCatalogPage(r.ctx, r.value("id"), offset, limit)
		return out, imageCatalogError(err)
	})
	s.private("POST /api/v1/duplicates/images/{id}/check", func(r *request) (any, error) {
		var req api.ImageCatalogCheckRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		out, err := s.app.CheckImageCatalog(r.ctx, r.value("id"), req.Paths)
		return out, imageCatalogError(err)
	})
}
