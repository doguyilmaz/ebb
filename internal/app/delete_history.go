package app

import (
	"errors"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/state"
)

// Publish a stranded intent before opening history. A live cleanup holds
// the operation lease, so browsing history cannot mark its action failed.
func (a *App) recordInterruptedDeletion(log *clean.OpLog) error {
	if !log.HasPendingDeletion() {
		return nil
	}
	access, err := a.serviceAccess()
	if errors.Is(err, ErrServiceChanging) {
		return nil
	}
	if err != nil {
		return err
	}
	defer access.Close()
	lease, err := state.TryLease(a.statePath("operation.lock"))
	if errors.Is(err, state.ErrLeaseBusy) {
		return nil
	}
	if err != nil {
		return err
	}
	defer lease.Close()
	return log.RecordInterruptedDeletion()
}
