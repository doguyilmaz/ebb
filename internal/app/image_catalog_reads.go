package app

import (
	"context"
	"errors"
	"fmt"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/dupes"
)

var ErrImageCatalogChanged = errors.New("image location or file changed; refresh the catalog before comparing")
var ErrImageCatalogPage = errors.New("image catalog page needs a valid offset and a limit between 1 and 256")
var ErrImageCatalogBatch = errors.New("image check needs unique catalog paths within 513 files and 512 MiB")

func (a *App) readyImageCatalogLocked(id string) (*imageCatalogEntry, error) {
	entry := a.imageCatalogs[id]
	if !validAppInspectionID(id) || entry == nil || entry.state.State != "ready" || entry.result == nil || !a.Env.Now().Before(entry.state.Expires) || a.shutdown != nil {
		return nil, ErrNoImageCatalog
	}
	return entry, nil
}

func (a *App) ImageCatalogPage(ctx context.Context, id string, offset, limit int) (api.ImageCatalogPage, error) {
	if err := ctx.Err(); err != nil {
		return api.ImageCatalogPage{}, err
	}
	if offset < 0 || limit < 1 || limit > 256 {
		return api.ImageCatalogPage{}, ErrImageCatalogPage
	}
	a.mu.Lock()
	entry, err := a.readyImageCatalogLocked(id)
	if err != nil {
		a.mu.Unlock()
		return api.ImageCatalogPage{}, err
	}
	result, expires := entry.result, entry.state.Expires
	a.mu.Unlock()
	page, err := result.Page(offset, limit)
	if err != nil {
		return api.ImageCatalogPage{}, ErrImageCatalogPage
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	current, err := a.readyImageCatalogLocked(id)
	if err != nil || current != entry || entry.result != result {
		return api.ImageCatalogPage{}, ErrNoImageCatalog
	}
	if err := ctx.Err(); err != nil {
		return api.ImageCatalogPage{}, err
	}
	return api.ImageCatalogPage{ID: id, Expires: expires, Page: page}, nil
}

// CheckImageCatalog revalidates a bounded group before/after native content
// work. It is point-in-time evidence, not an irrevocable grant or removal plan.
// Concurrent cancellation, expiry or shutdown prevents publishing this check.
func (a *App) CheckImageCatalog(ctx context.Context, id string, paths []string) (api.ImageCatalogCheck, error) {
	if err := ctx.Err(); err != nil {
		return api.ImageCatalogCheck{}, err
	}
	if len(paths) == 0 || len(paths) > 513 {
		return api.ImageCatalogCheck{}, ErrImageCatalogBatch
	}
	seen := map[string]bool{}
	for _, path := range paths {
		if !folderSearchPath(path) || seen[path] {
			return api.ImageCatalogCheck{}, ErrImageCatalogBatch
		}
		seen[path] = true
	}
	a.mu.Lock()
	entry, err := a.readyImageCatalogLocked(id)
	if err != nil {
		a.mu.Unlock()
		return api.ImageCatalogCheck{}, err
	}
	finish, err := a.reserveWorkLocked()
	if err != nil {
		a.mu.Unlock()
		return api.ImageCatalogCheck{}, err
	}
	result, expires := entry.result, entry.state.Expires
	a.mu.Unlock()
	defer finish()
	candidates := make([]dupes.ImageCandidate, 0, len(paths))
	var bytes uint64
	for _, path := range paths {
		candidate, err := result.RevalidateImage(ctx, path)
		if err != nil {
			if ctx.Err() != nil {
				return api.ImageCatalogCheck{}, ctx.Err()
			}
			return api.ImageCatalogCheck{}, fmt.Errorf("%w: %v", ErrImageCatalogChanged, err)
		}
		if candidate.LogicalBytes > (512<<20)-bytes {
			return api.ImageCatalogCheck{}, ErrImageCatalogBatch
		}
		bytes += candidate.LogicalBytes
		candidates = append(candidates, candidate)
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	current, err := a.readyImageCatalogLocked(id)
	if err != nil || current != entry || entry.result != result {
		return api.ImageCatalogCheck{}, ErrNoImageCatalog
	}
	if err := ctx.Err(); err != nil {
		return api.ImageCatalogCheck{}, err
	}
	return api.ImageCatalogCheck{ID: id, Root: entry.state.Path, Time: a.Env.Now(), Expires: expires, Candidates: candidates}, nil
}
