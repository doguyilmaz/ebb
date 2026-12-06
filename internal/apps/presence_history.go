package apps

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"path/filepath"
	"slices"
	"time"
)

const maxPresenceCandidates = 128
const maxPresenceHistoryBytes = 8 << 20
const presenceCandidateLifetime = 24 * time.Hour

var ErrPresenceHistoryFull = errors.New("application observation history reached its limit; dismiss existing records or start a new session")
var ErrPresenceCandidate = errors.New("this application observation expired or was dismissed")

// PresenceCandidate is informational. Its ID refers to helper-owned history,
// never a client-supplied past bundle, a measured location or a removal proof.
type PresenceCandidate struct {
	ID          string    `json:"id"`
	Application Bundle    `json:"application"`
	Detected    time.Time `json:"detected"`
	Checked     time.Time `json:"checked"`
	Expires     time.Time `json:"expires"`
	State       string    `json:"state"` // missing | unavailable
	Reason      string    `json:"reason"`
}

type presenceCandidateEntry struct {
	view        PresenceCandidate
	observation PresenceObservation
}

// PresenceHistory is immutable-by-update. Its helper owner serializes
// publication and releases it on session expiry. Catalogue comparison and
// retention perform no I/O. A failed catalogue read preserves the baseline.
type PresenceHistory struct {
	baseline     PresenceObservation
	launchAgents map[string][]observedLaunchAgent
	pending      []presenceCandidateEntry
	checked      time.Time
	valid        bool
}

func NewPresenceHistory(c Catalogue, now time.Time) (PresenceHistory, error) {
	observation, err := c.ObservePresence()
	if err != nil {
		return PresenceHistory{}, err
	}
	history := PresenceHistory{baseline: observation, checked: now, valid: true}
	if now.IsZero() || history.RetainedBytes() > maxPresenceHistoryBytes {
		return PresenceHistory{}, ErrPresenceHistoryFull
	}
	return history, nil
}

func (history PresenceHistory) Updated(ctx context.Context, current Catalogue, now time.Time) (PresenceHistory, error) {
	if !history.valid {
		return PresenceHistory{}, errors.New("application history needs an owned starting observation")
	}
	if now.Before(history.checked) {
		return PresenceHistory{}, errors.New("application observation predates its history")
	}
	if err := ctx.Err(); err != nil {
		return PresenceHistory{}, err
	}
	observation, err := current.ObservePresence()
	if err != nil {
		return PresenceHistory{}, err
	}
	index := indexPresence(current)
	changes, err := history.baseline.compare(ctx, current, index)
	if err != nil {
		return PresenceHistory{}, err
	}
	next := PresenceHistory{baseline: observation, checked: now, valid: true}
	seen := map[string]bool{}
	for _, pending := range history.pending {
		if !now.Before(pending.view.Expires) {
			continue
		}
		changes, err := pending.observation.compare(ctx, current, index)
		if err != nil {
			return PresenceHistory{}, err
		}
		if len(changes) == 0 || (changes[0].Kind != "missing" && changes[0].Kind != "unavailable") {
			continue
		}
		pending.view.State, pending.view.Reason, pending.view.Checked = changes[0].Kind, changes[0].Reason, now
		next.pending = append(next.pending, pending)
		seen[pending.view.Application.Path] = true
	}
	for _, change := range changes {
		app := change.Before
		if change.Kind != "missing" || seen[app.Path] || app.Apple || app.SystemProtected {
			continue
		}
		if len(next.pending) >= maxPresenceCandidates {
			return PresenceHistory{}, ErrPresenceHistoryFull
		}
		id, err := presenceNonce()
		if err != nil {
			return PresenceHistory{}, err
		}
		anchor := PresenceObservation{bundles: []Bundle{app}, source: history.baseline.source,
			launchAgents: history.launchAgents[app.Path], launchAgentsChecked: history.checked, valid: true}
		for _, parent := range history.baseline.directories {
			if parent.path == filepath.Dir(app.Path) {
				anchor.directories = []catalogueDirectory{parent}
				break
			}
		}
		view := PresenceCandidate{ID: id, Application: app, Detected: now, Checked: now, Expires: now.Add(presenceCandidateLifetime), State: change.Kind, Reason: change.Reason}
		next.pending = append(next.pending, presenceCandidateEntry{view: view, observation: anchor})
		seen[app.Path] = true
	}
	if next.RetainedBytes() > maxPresenceHistoryBytes {
		for index := range next.pending {
			next.pending[index].observation.launchAgents = nil
		}
		if next.RetainedBytes() > maxPresenceHistoryBytes {
			return PresenceHistory{}, ErrPresenceHistoryFull
		}
	}
	if err := ctx.Err(); err != nil {
		return PresenceHistory{}, err
	}
	return next, nil
}

func (history PresenceHistory) Candidates(now time.Time) []PresenceCandidate {
	values := []PresenceCandidate{}
	for _, pending := range history.pending {
		if now.Before(pending.view.Expires) {
			values = append(values, pending.view)
		}
	}
	return values
}

func (history PresenceHistory) Checked() time.Time { return history.checked }

// Pruned releases expired pending metadata even when a quiet observer only
// renews its session. It retains the baseline and does not create new records.
func (history PresenceHistory) Pruned(now time.Time) PresenceHistory {
	remaining := 0
	for _, entry := range history.pending {
		if now.Before(entry.view.Expires) {
			remaining++
		}
	}
	if remaining == len(history.pending) {
		return history
	}
	next := history
	next.pending = make([]presenceCandidateEntry, 0, remaining)
	for _, entry := range history.pending {
		if now.Before(entry.view.Expires) {
			next.pending = append(next.pending, entry)
		}
	}
	return next
}

// CandidateObservation exposes only another private metadata observation. A
// dedicated absent-bundle inspection must establish fresh presence/ownership.
func (history PresenceHistory) CandidateObservation(id string, now time.Time) (PresenceObservation, error) {
	for _, pending := range history.pending {
		if pending.view.ID == id && now.Before(pending.view.Expires) {
			return pending.observation, nil
		}
	}
	return PresenceObservation{}, ErrPresenceCandidate
}

func (history PresenceHistory) Dismiss(id string, now time.Time) (PresenceHistory, error) {
	index := slices.IndexFunc(history.pending, func(entry presenceCandidateEntry) bool { return entry.view.ID == id && now.Before(entry.view.Expires) })
	if index < 0 {
		return PresenceHistory{}, ErrPresenceCandidate
	}
	next := history
	next.pending = make([]presenceCandidateEntry, 0, len(history.pending)-1)
	next.pending = append(next.pending, history.pending[:index]...)
	next.pending = append(next.pending, history.pending[index+1:]...)
	return next, nil
}

// RetainedBytes is a conservative charge, not a Go heap-size measurement. It
// deliberately counts shared strings/recipes again to keep ownership bounded.
func (history PresenceHistory) RetainedBytes() uint64 {
	bytes := uint64(4096) + presenceObservationBytes(history.baseline) + uint64(cap(history.pending)-len(history.pending))*1024
	for path, agents := range history.launchAgents {
		bytes += uint64(len(path)+128) + observedLaunchAgentBytes(agents)
	}
	for _, pending := range history.pending {
		bytes += 1024 + uint64(len(pending.view.ID)+len(pending.view.Reason)) + presenceObservationBytes(pending.observation)
	}
	return bytes
}

func presenceObservationBytes(observation PresenceObservation) uint64 {
	bytes := uint64(256) + observedLaunchAgentBytes(observation.launchAgents)
	for _, app := range observation.bundles {
		bytes += 512 + uint64(len(app.Name)+len(app.BundleID)+len(app.Version)+len(app.Path)+len(app.Executable)+len(app.MetadataRevision)+len(app.stamp.resolved)+len(app.stamp.infoPath))
	}
	for _, parent := range observation.directories {
		bytes += 128 + uint64(len(parent.path))
	}
	for _, path := range observation.source.Directories {
		bytes += 64 + uint64(len(path))
	}
	for _, path := range observation.source.AdditionalBundles {
		bytes += 64 + uint64(len(path))
	}
	return bytes
}

func presenceNonce() (string, error) {
	var bytes [16]byte
	if _, err := rand.Read(bytes[:]); err != nil {
		return "", err
	}
	return hex.EncodeToString(bytes[:]), nil
}
