package app

import (
	"context"
	"errors"
	"slices"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/apps"
)

const appPresenceLifetime = 30 * time.Minute
const maxAppPresenceSessions = 2

var ErrNoAppPresence = errors.New("application observation session expired or was stopped; start it again")
var ErrAppPresenceChanged = errors.New("application observation settings changed; start a new session")

type appPresenceSession struct {
	id               string
	created, expires time.Time
	source           apps.CatalogueSource
	config           [32]byte
	history          apps.PresenceHistory
	issues           []apps.CatalogueIssue
	message          string
	stop             context.CancelFunc
	expiry           *time.Timer
}

type appPresenceReader func(context.Context, apps.CatalogueSource) (apps.Catalogue, error)

func readPresenceCatalogue(ctx context.Context, source apps.CatalogueSource) (apps.Catalogue, error) {
	return source.Read(ctx)
}

func (a *App) StartAppPresence(ctx context.Context, request api.AppPresenceRequest) (api.AppPresenceState, error) {
	return a.startAppPresence(ctx, request, readPresenceCatalogue)
}

func (a *App) startAppPresence(ctx context.Context, request api.AppPresenceRequest, read appPresenceReader) (api.AppPresenceState, error) {
	if err := ctx.Err(); err != nil {
		return api.AppPresenceState{}, err
	}
	if !validAppInspectionID(request.ID) {
		return api.AppPresenceState{}, errors.New("application observation needs a new 32-character lowercase hexadecimal id")
	}
	config := a.appInspectionConfigStamp(a.reloadConfig())
	source, err := a.appCatalogueSource(request.Paths)
	if err != nil {
		return api.AppPresenceState{}, err
	}
	a.mu.Lock()
	a.pruneAppPresenceLocked()
	if err := a.admissionErrorLocked(); err != nil {
		a.mu.Unlock()
		return api.AppPresenceState{}, err
	}
	if _, cancelled := a.cancelledAppPresence[request.ID]; cancelled {
		a.mu.Unlock()
		return api.AppPresenceState{}, ErrNoAppPresence
	}
	if a.appPresence[request.ID] != nil {
		a.mu.Unlock()
		return api.AppPresenceState{}, errors.New("application observation id was already used")
	}
	if len(a.appPresence) >= maxAppPresenceSessions || a.presenceReads >= maxAppPresenceSessions || a.workActive {
		a.mu.Unlock()
		return api.AppPresenceState{}, ErrWorkBusy
	}
	if a.appPresence == nil {
		a.appPresence = map[string]*appPresenceSession{}
	}
	now := a.Env.Now()
	entry := &appPresenceSession{id: request.ID, created: now, source: source, config: config}
	a.appPresence[request.ID] = entry
	a.renewAppPresenceLocked(entry)
	a.mu.Unlock()
	state, err := a.readAppPresence(ctx, entry, read)
	if err != nil {
		a.mu.Lock()
		if a.appPresence[request.ID] == entry {
			a.retireAppPresenceLocked(entry)
		}
		a.mu.Unlock()
	}
	return state, err
}

func (a *App) RefreshAppPresence(ctx context.Context, id string) (api.AppPresenceState, error) {
	return a.refreshAppPresence(ctx, id, readPresenceCatalogue)
}

func (a *App) refreshAppPresence(ctx context.Context, id string, read appPresenceReader) (api.AppPresenceState, error) {
	config := a.appInspectionConfigStamp(a.reloadConfig())
	a.mu.Lock()
	entry, err := a.appPresenceLocked(id, config)
	a.mu.Unlock()
	if err != nil {
		return api.AppPresenceState{}, err
	}
	return a.readAppPresence(ctx, entry, read)
}

func (a *App) readAppPresence(requestCtx context.Context, entry *appPresenceSession, read appPresenceReader) (api.AppPresenceState, error) {
	if err := requestCtx.Err(); err != nil {
		return api.AppPresenceState{}, err
	}
	access, err := a.serviceAccess()
	if err != nil {
		return api.AppPresenceState{}, err
	}
	ctx, cancel := context.WithTimeout(requestCtx, 2*time.Minute)
	registered := false
	defer func() {
		cancel()
		access.Close()
		if registered {
			a.mu.Lock()
			a.presenceReads--
			a.mu.Unlock()
			a.operations.Done()
		}
	}()
	a.mu.Lock()
	if a.appPresence[entry.id] != entry {
		a.mu.Unlock()
		return api.AppPresenceState{}, ErrNoAppPresence
	}
	if err := a.admissionErrorLocked(); err != nil {
		a.mu.Unlock()
		return api.AppPresenceState{}, err
	}
	if entry.stop != nil || a.presenceReads >= maxAppPresenceSessions || a.workActive {
		a.mu.Unlock()
		return api.AppPresenceState{}, ErrWorkBusy
	}
	entry.stop = cancel
	previous := entry.history
	epoch := a.workEpoch
	a.presenceReads++
	a.operations.Add(1)
	registered = true
	a.mu.Unlock()
	catalogue, readErr := read(ctx, entry.source)
	var history apps.PresenceHistory
	var historyErr error
	if readErr == nil && catalogue.Complete && ctx.Err() == nil {
		if previous.Checked().IsZero() {
			history, historyErr = apps.NewPresenceHistory(catalogue, a.Env.Now())
		} else {
			history, historyErr = previous.Updated(ctx, catalogue, a.Env.Now())
		}
		if historyErr == nil && a.Env.OS() == "darwin" {
			history = history.CaptureLaunchAgents(ctx, a.Env.Home(), a.Env.SharedLaunchAgentDirectory())
		}
	}
	config := a.appInspectionConfigStamp(a.reloadConfig())
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.appPresence[entry.id] != entry {
		return api.AppPresenceState{}, ErrNoAppPresence
	}
	entry.stop = nil
	if config != entry.config {
		a.retireAppPresenceLocked(entry)
		return api.AppPresenceState{}, ErrAppPresenceChanged
	}
	if err := a.admissionErrorLocked(); err != nil {
		return api.AppPresenceState{}, err
	}
	if !a.Env.Now().Before(entry.expires) {
		a.retireAppPresenceLocked(entry)
		return api.AppPresenceState{}, ErrNoAppPresence
	}
	if a.workActive || a.workEpoch != epoch {
		return api.AppPresenceState{}, ErrWorkBusy
	}
	if err := ctx.Err(); err != nil {
		return api.AppPresenceState{}, err
	}
	if readErr != nil {
		entry.issues = nil
		entry.message = "The app library could not be checked. The previous observations are kept."
		a.retireAbsentAppReviewsLocked(entry, "")
		return a.appPresenceViewLocked(entry), nil
	}
	if !catalogue.Complete {
		entry.issues = slices.Clone(catalogue.Issues)
		entry.message = "Some app locations could not be checked. The previous observations are kept."
		a.retireAbsentAppReviewsLocked(entry, "")
		return a.appPresenceViewLocked(entry), nil
	}
	if historyErr != nil {
		entry.issues = nil
		entry.message = "This observation could not be retained. The previous observations are kept."
		if errors.Is(historyErr, apps.ErrPresenceHistoryFull) {
			entry.message = historyErr.Error()
		}
		a.retireAbsentAppReviewsLocked(entry, "")
		return a.appPresenceViewLocked(entry), nil
	}
	entry.history, entry.message, entry.issues = history, "", nil
	a.reconcileAbsentAppReviewsLocked(entry)
	a.renewAppPresenceLocked(entry)
	return a.appPresenceViewLocked(entry), nil
}

func (a *App) AppPresence(id string, keepAlive bool) (api.AppPresenceState, error) {
	config := a.appInspectionConfigStamp(a.reloadConfig())
	a.mu.Lock()
	defer a.mu.Unlock()
	entry, err := a.appPresenceLocked(id, config)
	if err != nil {
		return api.AppPresenceState{}, err
	}
	if keepAlive {
		a.renewAppPresenceLocked(entry)
	}
	return a.appPresenceViewLocked(entry), nil
}

func (a *App) DismissAppPresence(id, candidate string) (api.AppPresenceState, error) {
	config := a.appInspectionConfigStamp(a.reloadConfig())
	a.mu.Lock()
	defer a.mu.Unlock()
	entry, err := a.appPresenceLocked(id, config)
	if err != nil {
		return api.AppPresenceState{}, err
	}
	if entry.stop != nil {
		return api.AppPresenceState{}, ErrWorkBusy
	}
	history, err := entry.history.Dismiss(candidate, a.Env.Now())
	if err != nil {
		return api.AppPresenceState{}, err
	}
	entry.history = history
	a.retireAbsentAppReviewsLocked(entry, candidate)
	a.renewAppPresenceLocked(entry)
	return a.appPresenceViewLocked(entry), nil
}

func (a *App) StopAppPresence(id string) error {
	if !validAppInspectionID(id) {
		return ErrNoAppPresence
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	a.pruneAppPresenceLocked()
	if a.shutdown != nil {
		return nil
	}
	if entry := a.appPresence[id]; entry != nil {
		a.retireAppPresenceLocked(entry)
	}
	if a.cancelledAppPresence == nil {
		a.cancelledAppPresence = map[string]time.Time{}
	}
	if len(a.cancelledAppPresence) >= 64 {
		var oldest string
		for id, expiry := range a.cancelledAppPresence {
			if oldest == "" || expiry.Before(a.cancelledAppPresence[oldest]) {
				oldest = id
			}
		}
		delete(a.cancelledAppPresence, oldest)
	}
	a.cancelledAppPresence[id] = a.Env.Now().Add(appPresenceLifetime)
	return nil
}

func (a *App) appPresenceLocked(id string, config [32]byte) (*appPresenceSession, error) {
	a.pruneAppPresenceLocked()
	if err := a.admissionErrorLocked(); err != nil {
		return nil, err
	}
	entry := a.appPresence[id]
	if entry == nil {
		return nil, ErrNoAppPresence
	}
	if entry.config != config {
		a.retireAppPresenceLocked(entry)
		return nil, ErrAppPresenceChanged
	}
	return entry, nil
}

func (a *App) appPresenceViewLocked(entry *appPresenceSession) api.AppPresenceState {
	state := "watching"
	if entry.message != "" {
		state = "needs-refresh"
	}
	if entry.stop != nil {
		state = "refreshing"
	}
	checked := entry.history.Checked()
	var last *time.Time
	if checked.IsZero() {
		if entry.message == "" {
			state = "starting"
		}
	} else {
		last = &checked
	}
	values := entry.history.Candidates(a.Env.Now())
	for i := range values {
		if entry.expires.Before(values[i].Expires) {
			values[i].Expires = entry.expires
		}
	}
	return api.AppPresenceState{ID: entry.id, State: state, Created: entry.created, Expires: entry.expires, Checked: last, Locations: slices.Clone(entry.source.Directories), Candidates: values, Issues: slices.Clone(entry.issues), Error: entry.message}
}

func (a *App) renewAppPresenceLocked(entry *appPresenceSession) {
	entry.expires = a.Env.Now().Add(appPresenceLifetime)
	if entry.expiry != nil {
		entry.expiry.Reset(appPresenceLifetime)
		return
	}
	entry.expiry = time.AfterFunc(appPresenceLifetime, func() { a.expireAppPresence(entry) })
}

func (a *App) expireAppPresence(entry *appPresenceSession) {
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.appPresence[entry.id] == entry && !a.Env.Now().Before(entry.expires) {
		a.retireAppPresenceLocked(entry)
	}
}

func (a *App) retireAppPresenceLocked(entry *appPresenceSession) {
	delete(a.appPresence, entry.id)
	a.retireAbsentAppReviewsLocked(entry, "")
	if entry.stop != nil {
		entry.stop()
		entry.stop = nil
	}
	if entry.expiry != nil {
		entry.expiry.Stop()
		entry.expiry = nil
	}
	entry.history = apps.PresenceHistory{}
}

func (a *App) retireChangedAppPresenceReviewsLocked(config [32]byte) {
	for _, entry := range a.appPresence {
		if entry.config != config {
			// Revoke measurement/plan owners immediately. Keep the session's
			// existing one-shot settings-changed response; its next access or
			// admitted read completion retires the history and timer.
			a.retireAbsentAppReviewsLocked(entry, "")
		}
	}
}

func (a *App) pruneAppPresenceLocked() {
	now := a.Env.Now()
	for _, entry := range a.appPresence {
		if !now.Before(entry.expires) {
			a.retireAppPresenceLocked(entry)
		} else if entry.stop == nil {
			entry.history = entry.history.Pruned(now)
		}
	}
	for id, expiry := range a.cancelledAppPresence {
		if !now.Before(expiry) {
			delete(a.cancelledAppPresence, id)
		}
	}
}
