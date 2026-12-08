package app

import (
	"crypto/subtle"
	"errors"
	"fmt"
	"time"

	"github.com/doguyilmaz/ebb/internal/state"
)

var (
	ErrHandoffPreparing = errors.New("ebb is preparing to restart; try again shortly")
	ErrHandoffTicket    = errors.New("the engine handoff expired or belongs to another request")
	ErrPendingReviews   = errors.New("finish pending cleanup reviews before updating the engine")
)

const handoffLifetime = 30 * time.Second

// HandoffTicket reserves this idle engine. It is returned only to the local
// machine-token owner and is submitted in a body, never a URL.
type HandoffTicket struct {
	Ticket  string    `json:"ticket"`
	Expires time.Time `json:"expires"`
}

type handoffReservation struct {
	HandoffTicket
	lease *state.Lease
	timer *time.Timer
}

func (a *App) admissionErrorLocked() error {
	if a.shutdown != nil {
		return ErrShuttingDown
	}
	if a.handoff != nil {
		if time.Now().Before(a.handoff.Expires) {
			return ErrHandoffPreparing
		}
		a.releaseHandoffLocked()
	}
	return nil
}

// PrepareHandoff atomically refuses active work and unexpired, unexecuted
// plans, then closes admission while holding the shared heavy-operation lease.
func (a *App) PrepareHandoff() (HandoffTicket, error) {
	return a.prepareHandoff(handoffLifetime)
}

func (a *App) prepareHandoff(lifetime time.Duration) (HandoffTicket, error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	if err := a.admissionErrorLocked(); err != nil {
		return HandoffTicket{}, err
	}
	if a.workActive || a.running || a.cleaning || a.dupes.running {
		return HandoffTicket{}, ErrWorkBusy
	}
	for _, entry := range a.plans {
		if !entry.ran && a.Env.Now().Before(entry.plan.Expires) {
			return HandoffTicket{}, ErrPendingReviews
		}
	}
	lease, err := state.TryLease(a.statePath("operation.lock"))
	if errors.Is(err, state.ErrLeaseBusy) {
		return HandoffTicket{}, ErrWorkBusy
	}
	if err != nil {
		return HandoffTicket{}, fmt.Errorf("reserve engine handoff: %w", err)
	}
	ticket := HandoffTicket{Ticket: state.NewToken(), Expires: time.Now().Add(lifetime)}
	reservation := &handoffReservation{HandoffTicket: ticket, lease: lease}
	a.handoff = reservation
	reservation.timer = time.AfterFunc(lifetime, func() {
		a.mu.Lock()
		defer a.mu.Unlock()
		if a.handoff == reservation {
			a.releaseHandoffLocked()
		}
	})
	return ticket, nil
}

func (a *App) validHandoffLocked(ticket string) bool {
	return a.handoff != nil && time.Now().Before(a.handoff.Expires) &&
		subtle.ConstantTimeCompare([]byte(a.handoff.Ticket), []byte(ticket)) == 1
}

func (a *App) releaseHandoffLocked() {
	if reservation := a.handoff; reservation != nil {
		reservation.timer.Stop()
		reservation.lease.Close()
		a.handoff = nil
	}
}

func (a *App) AbortHandoff(ticket string) error {
	a.mu.Lock()
	defer a.mu.Unlock()
	if !a.validHandoffLocked(ticket) {
		return ErrHandoffTicket
	}
	a.releaseHandoffLocked()
	return nil
}

// CommitHandoff closes admission permanently under the same mutex that
// validates the reservation. The server owner must then drain and exit.
func (a *App) CommitHandoff(ticket string) error {
	a.mu.Lock()
	if !a.validHandoffLocked(ticket) {
		a.mu.Unlock()
		return ErrHandoffTicket
	}
	_, stopScan, stopDuplicates := a.beginShutdownLocked()
	a.mu.Unlock()
	if stopScan != nil {
		stopScan()
	}
	if stopDuplicates != nil {
		stopDuplicates()
	}
	return nil
}
