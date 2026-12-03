package app

import (
	"errors"
	"fmt"

	"github.com/doguyilmaz/ebb/internal/state"
)

var ErrWorkBusy = errors.New("another ebb task is changing this scan; try again after it finishes")

// reserveWorkLocked is called after the ordinary in-process admission checks,
// with a.mu held. The returned function retains the lease through callbacks.
func (a *App) reserveWorkLocked() (func(), error) {
	if err := a.admissionErrorLocked(); err != nil {
		return nil, err
	}
	if a.workActive {
		return nil, ErrWorkBusy
	}
	access, err := a.serviceAccess()
	if err != nil {
		return nil, err
	}
	lease, err := state.TryLease(a.statePath("operation.lock"))
	if errors.Is(err, state.ErrLeaseBusy) {
		access.Close()
		return nil, ErrWorkBusy
	}
	if err != nil {
		access.Close()
		return nil, fmt.Errorf("reserve saved scan: %w", err)
	}
	a.workActive = true
	a.workEpoch++
	a.operations.Add(1)
	return func() {
		a.mu.Lock()
		lease.Close()
		access.Close()
		a.workActive = false
		a.mu.Unlock()
		a.operations.Done()
	}, nil
}

// refreshWorkSnapshot runs while this operation owns the process-wide lease.
// Another cooperating process may have published a newer scan since this App
// last used its cache. Refresh before setting up work from that snapshot.
func (a *App) refreshWorkSnapshot() (*ScanResult, error) {
	a.mu.Lock()
	saved := fileNow(a.statePath("last.json"))
	if saved == nil {
		a.mu.Unlock()
		return nil, ErrNeverScanned
	}
	if a.cur != nil && sameSave(saved, a.curFile) {
		r := a.cur
		a.mu.Unlock()
		return r, nil
	}
	hadSnapshot := a.cur != nil
	a.mu.Unlock()
	r, err := readLast(a)
	if err != nil {
		return nil, err
	}
	a.mu.Lock()
	a.curGen++
	a.dropPackages()
	a.acceptSavedResultLocked(r, saved)
	notify := a.externalReload
	a.mu.Unlock()
	a.rewatch(r)
	if hadSnapshot && notify != nil {
		notify(r)
	}
	return r, nil
}
