package app

import (
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/apps"
)

// These helpers run under a.mu. They inspect bounded immutable history and
// cached configuration only; native/file reads must remain outside this lock.
func (a *App) absentInspectionSourceLocked(selection api.AppPresenceSelection, config [32]byte) (*appPresenceSession, apps.PresenceObservation, string, time.Time, error) {
	entry, err := a.appPresenceLocked(selection.Session, config)
	if err != nil {
		return nil, apps.PresenceObservation{}, "", time.Time{}, err
	}
	if err := a.absentInspectionOwnerLocked(entry, selection.Candidate, config); err != nil {
		return nil, apps.PresenceObservation{}, "", time.Time{}, err
	}
	observation, err := entry.history.CandidateObservation(selection.Candidate, a.Env.Now())
	if err != nil {
		return nil, apps.PresenceObservation{}, "", time.Time{}, err
	}
	for _, candidate := range entry.history.Candidates(a.Env.Now()) {
		if candidate.ID == selection.Candidate {
			return entry, observation, candidate.Application.Path, candidate.Expires, nil
		}
	}
	return nil, apps.PresenceObservation{}, "", time.Time{}, apps.ErrPresenceCandidate
}

func (a *App) absentInspectionOwnerLocked(entry *appPresenceSession, candidate string, config [32]byte) error {
	if err := a.admissionErrorLocked(); err != nil {
		return err
	}
	if a.appPresence[entry.id] != entry || !a.Env.Now().Before(entry.expires) {
		return ErrNoAppPresence
	}
	if config != entry.config || a.appInspectionConfigStamp(a.cfg) != config {
		return ErrAppPresenceChanged
	}
	if entry.stop != nil {
		return ErrWorkBusy
	}
	if entry.message != "" {
		return ErrAppInspectionChanged
	}
	for _, value := range entry.history.Candidates(a.Env.Now()) {
		if value.ID == candidate {
			if value.State != "missing" {
				return apps.ErrAppAbsenceUnknown
			}
			return nil
		}
	}
	return apps.ErrPresenceCandidate
}

// Retire admitted work and settled private scopes together. A running plan
// retains its receipt/proof owner until it drains; its per-item callback sees
// the retired session/candidate and refuses remaining items.
func (a *App) retireAbsentAppReviewsLocked(owner *appPresenceSession, candidate string) {
	for _, entry := range a.appInspections {
		if entry.presence != owner || candidate != "" && entry.candidate != candidate {
			continue
		}
		if entry.stop != nil {
			entry.state.State = "cancelling"
			entry.stop()
		} else {
			entry.state.State = "expired"
			entry.state.Error = ErrNoAppInspection.Error()
		}
		entry.result, entry.bytes = nil, 0
		if entry.expiry != nil {
			entry.expiry.Stop()
			entry.expiry = nil
		}
	}
	for _, entry := range a.plans {
		if !entry.running && entry.appPresence == owner && (candidate == "" || entry.appCandidate == candidate) {
			entry.retireAppInspectionProof()
		}
	}
}

func (a *App) reconcileAbsentAppReviewsLocked(owner *appPresenceSession) {
	for _, entry := range a.appInspections {
		if entry.presence == owner && a.absentInspectionOwnerLocked(owner, entry.candidate, entry.config) != nil {
			a.retireAbsentAppReviewsLocked(owner, entry.candidate)
		}
	}
	for _, entry := range a.plans {
		if !entry.running && entry.appPresence == owner && a.absentInspectionOwnerLocked(owner, entry.appCandidate, entry.appInspectionConfig) != nil {
			entry.retireAppInspectionProof()
		}
	}
}
