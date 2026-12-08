package app

import (
	"errors"
	"fmt"

	"github.com/doguyilmaz/ebb/internal/state"
)

var ErrServiceChanging = errors.New("ebb is updating its background service; try again shortly")

func (a *App) serviceAccess() (*state.Lease, error) {
	lease, err := state.TrySharedLease(a.statePath(state.ServiceTransitionLock))
	if errors.Is(err, state.ErrLeaseBusy) {
		return nil, ErrServiceChanging
	}
	if err != nil {
		return nil, fmt.Errorf("reserve service access: %w", err)
	}
	return lease, nil
}
