package app

import (
	"context"
	"errors"

	"github.com/doguyilmaz/ebb/internal/volume"
)

var ErrCapacityScanChanged = errors.New("the scan changed; refresh before reading its volume capacity")

func (a *App) CurrentCapacity(ctx context.Context, scanID string) (volume.CurrentCapacity, error) {
	r, err := a.Last()
	if err != nil {
		return volume.CurrentCapacity{}, err
	}
	if scanID == "" || r.Meta.ID != scanID {
		return volume.CurrentCapacity{}, ErrCapacityScanChanged
	}
	current, err := volume.ReadCurrent(ctx, r.Tree.RootPath(), r.Meta.FSEvents)
	if err != nil {
		return volume.CurrentCapacity{}, err
	}
	latest, err := a.Last()
	if err != nil {
		return volume.CurrentCapacity{}, err
	}
	if latest.Meta.ID != r.Meta.ID || latest.Meta.Root != r.Meta.Root {
		return volume.CurrentCapacity{}, ErrCapacityScanChanged
	}
	current.ScanID, current.Root, current.CheckedAt = r.Meta.ID, r.Meta.Root, a.Env.Now()
	return current, nil
}
