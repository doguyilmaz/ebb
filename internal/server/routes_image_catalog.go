package server

import (
	"errors"
	"net/http"
	"strconv"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/dupes"
)

func imageCatalogError(err error) error {
	switch {
	case errors.Is(err, app.ErrNoImageCatalog):
		return coded(http.StatusGone, "image-catalog-expired", err.Error())
	case errors.Is(err, app.ErrImageCatalogChanged):
		return coded(http.StatusConflict, "image-catalog-changed", err.Error())
	case errors.Is(err, app.ErrImageCatalogRequest), errors.Is(err, app.ErrImageCatalogPage), errors.Is(err, app.ErrImageCatalogBatch), errors.Is(err, dupes.ErrInvalidScope), errors.Is(err, dupes.ErrExcludedScope):
		return coded(http.StatusBadRequest, "invalid-image-catalog", err.Error())
	default:
		return err
	}
}

func (s *Server) imageCatalogRoutes() {
	// Local bearer only. Personal folder paths never enter the paired SSE feed.
	s.local("POST /api/v1/duplicates/images", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		var req api.ImageCatalogRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		out, err := s.app.StartImageCatalogContext(r.Context(), req, nil, nil)
		if err != nil {
			return nil, imageCatalogError(err)
		}
		return accepted{out}, nil
	})
	s.local("GET /api/v1/duplicates/images/{id}", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		out, err := s.app.ImageCatalog(r.Context(), r.PathValue("id"), r.URL.Query().Get("wait") == "1")
		return out, imageCatalogError(err)
	})
	s.local("DELETE /api/v1/duplicates/images/{id}", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		out, err := s.app.CancelImageCatalog(r.Context(), r.PathValue("id"))
		return out, imageCatalogError(err)
	})
	s.local("GET /api/v1/duplicates/images/{id}/entries", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		offset, limit := 0, 256
		var err error
		if raw := r.URL.Query().Get("offset"); raw != "" {
			offset, err = strconv.Atoi(raw)
			if err != nil {
				return nil, imageCatalogError(app.ErrImageCatalogPage)
			}
		}
		if raw := r.URL.Query().Get("limit"); raw != "" {
			limit, err = strconv.Atoi(raw)
			if err != nil {
				return nil, imageCatalogError(app.ErrImageCatalogPage)
			}
		}
		out, err := s.app.ImageCatalogPage(r.Context(), r.PathValue("id"), offset, limit)
		return out, imageCatalogError(err)
	})
	s.local("POST /api/v1/duplicates/images/{id}/check", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		var req api.ImageCatalogCheckRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		out, err := s.app.CheckImageCatalog(r.Context(), r.PathValue("id"), req.Paths)
		return out, imageCatalogError(err)
	})
}
