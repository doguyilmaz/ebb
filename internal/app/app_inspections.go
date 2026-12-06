package app

import (
	"context"
	"errors"
	"fmt"
	"path/filepath"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/rules"
	"github.com/doguyilmaz/ebb/internal/walk"
)

const appInspectionLifetime = 5 * time.Minute
const maxAppInspectionBytes = 128 << 20

var ErrNoAppInspection = errors.New("application inspection expired or is unavailable; inspect the app again")
var errAppInspectionCatalogueChanged = errors.New("the application changed since it was listed; refresh the library")

type appInspectionEntry struct {
	state     api.AppInspectionState
	result    *apps.Inspection
	stop      context.CancelFunc
	done      chan struct{}
	bytes     uint64
	expiry    *time.Timer
	config    [32]byte
	presence  *appPresenceSession
	candidate string
}

func (a *App) appCatalogueSource(paths []string) (apps.CatalogueSource, error) {
	if len(paths) > 32 {
		return apps.CatalogueSource{}, errors.New("choose at most 32 additional applications")
	}
	source := apps.DefaultCatalogueSource(a.Env)
	if root := a.Config().Scan.Root; root != "" {
		source.Directories = append(source.Directories, rules.Expand(a.Env, root))
	}
	for _, path := range paths {
		if !filepath.IsAbs(path) || filepath.Clean(path) != path || len(path) > 4096 || !utf8.ValidString(path) || strings.ContainsRune(path, 0) || !strings.EqualFold(filepath.Ext(path), ".app") {
			return apps.CatalogueSource{}, errors.New("choose a plain absolute application path")
		}
		if parent := filepath.Dir(path); !slices.Contains(source.Directories, parent) {
			source.Directories = append(source.Directories, parent)
		}
		if !slices.Contains(source.AdditionalBundles, path) {
			source.AdditionalBundles = append(source.AdditionalBundles, path)
		}
	}
	return source, nil
}

func (a *App) AppCatalogue(ctx context.Context, paths []string) (apps.Catalogue, error) {
	access, err := a.serviceAccess()
	if err != nil {
		return apps.Catalogue{}, err
	}
	defer access.Close()
	a.reloadConfig()
	source, err := a.appCatalogueSource(paths)
	if err != nil {
		return apps.Catalogue{}, err
	}
	return source.Read(ctx)
}

func validAppInspectionID(id string) bool {
	return len(id) == 32 && !strings.ContainsFunc(id, func(r rune) bool { return !(r >= '0' && r <= '9' || r >= 'a' && r <= 'f') })
}

func (a *App) StartAppInspection(req api.AppInspectionRequest, progress, done func(api.AppInspectionState)) (api.AppInspectionState, error) {
	return a.StartAppInspectionContext(context.Background(), req, progress, done)
}

func (a *App) StartAppInspectionContext(requestCtx context.Context, req api.AppInspectionRequest, progress, done func(api.AppInspectionState)) (api.AppInspectionState, error) {
	if err := requestCtx.Err(); err != nil {
		return api.AppInspectionState{}, err
	}
	if !validAppInspectionID(req.ID) {
		return api.AppInspectionState{}, errors.New("application inspection needs a new 32-character lowercase hexadecimal id")
	}
	if len(req.ExpectedMetadataRevision) > 128 || strings.ContainsFunc(req.ExpectedMetadataRevision, func(r rune) bool { return r < 33 || r > 126 }) {
		return api.AppInspectionState{}, errors.New("invalid application observation revision")
	}
	cfg := a.reloadConfig()
	configStamp := a.appInspectionConfigStamp(cfg)
	var source apps.CatalogueSource
	if req.Presence == nil {
		paths := slices.Clone(req.Paths)
		if !slices.Contains(paths, req.Path) {
			paths = append(paths, req.Path)
		}
		var err error
		source, err = a.appCatalogueSource(paths)
		if err != nil {
			return api.AppInspectionState{}, err
		}
	} else if req.Path != "" || len(req.Paths) != 0 || req.ExpectedMetadataRevision != "" || !validAppInspectionID(req.Presence.Session) || !validAppInspectionID(req.Presence.Candidate) {
		return api.AppInspectionState{}, errors.New("a leftover review needs only its observation session and candidate")
	}
	a.mu.Lock()
	if err := requestCtx.Err(); err != nil {
		a.mu.Unlock()
		return api.AppInspectionState{}, err
	}
	if a.appInspections == nil {
		a.appInspections = map[string]*appInspectionEntry{}
	}
	a.pruneAppInspectionsLocked()
	if expires, ok := a.cancelledAppInspections[req.ID]; ok && a.Env.Now().Before(expires) {
		a.mu.Unlock()
		return api.AppInspectionState{}, errors.New("application inspection request was cancelled")
	}
	if a.appInspections[req.ID] != nil {
		a.mu.Unlock()
		return api.AppInspectionState{}, errors.New("application inspection id was already used")
	}
	if a.activeAppInspection != "" {
		a.mu.Unlock()
		return api.AppInspectionState{}, ErrWorkBusy
	}
	var observation apps.PresenceObservation
	var presence *appPresenceSession
	var candidate string
	var candidateExpiry time.Time
	if req.Presence != nil {
		var err error
		presence, observation, req.Path, candidateExpiry, err = a.absentInspectionSourceLocked(*req.Presence, configStamp)
		if err != nil {
			a.mu.Unlock()
			return api.AppInspectionState{}, err
		}
		candidate = req.Presence.Candidate
	}
	finish, err := a.reserveWorkLocked()
	if err != nil {
		a.mu.Unlock()
		return api.AppInspectionState{}, err
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	now := a.Env.Now()
	expires := now.Add(appInspectionLifetime)
	if presence != nil {
		a.renewAppPresenceLocked(presence)
		if candidateExpiry.Before(expires) {
			expires = candidateExpiry
		}
	}
	entry := &appInspectionEntry{state: api.AppInspectionState{ID: req.ID, Path: req.Path, State: "running", Created: now, Expires: expires}, stop: cancel, done: make(chan struct{}), config: configStamp, presence: presence, candidate: candidate}
	a.appInspections[req.ID] = entry
	a.activeAppInspection = req.ID
	// Keep final publication/notification owned after releasing the work lease,
	// so ready/wait responses never race a still-held inspection lease.
	a.operations.Add(1)
	initial := entry.state
	a.mu.Unlock()
	go func() {
		defer a.operations.Done()
		var result *apps.Inspection
		var workErr error
		defer func() {
			if workErr == nil {
				workErr = ctx.Err()
			}
			cancel()
			finish()
			var currentConfig [32]byte
			if workErr == nil {
				currentConfig = a.appInspectionConfigStamp(a.reloadConfig())
			}
			a.mu.Lock()
			entry.stop = nil
			if workErr == nil && currentConfig != entry.config {
				workErr = ErrAppInspectionChanged
			}
			if workErr == nil && entry.presence != nil {
				workErr = a.absentInspectionOwnerLocked(entry.presence, entry.candidate, entry.config)
			}
			if workErr == nil && a.shutdown != nil {
				workErr = ErrShuttingDown
			}
			switch {
			case errors.Is(workErr, context.Canceled):
				entry.state.State = "cancelled"
			case workErr != nil:
				entry.state.State = "failed"
				entry.state.Error = workErr.Error()
				if errors.Is(workErr, errAppInspectionCatalogueChanged) {
					entry.state.ErrorCode = "app-inspection-catalogue-changed"
				}
			default:
				entry.bytes = result.RetainedBytes()
				checkedAt := a.Env.Now()
				if !checkedAt.Before(entry.state.Expires) {
					entry.state.State = "expired"
					entry.state.Error = ErrNoAppInspection.Error()
					entry.bytes = 0
				} else if entry.bytes > 64<<20 {
					entry.state.State = "failed"
					entry.state.Error = "This inspection is too large to retain. Review a smaller location or use the disk scan."
					entry.bytes = 0
				} else {
					entry.result = result
					entry.state.CheckedAt = &checkedAt
					entry.state.State = "ready"
					a.limitAppInspectionCacheLocked(entry)
					entry.expiry = time.AfterFunc(entry.state.Expires.Sub(a.Env.Now()), func() {
						a.mu.Lock()
						defer a.mu.Unlock()
						if a.appInspections[req.ID] == entry {
							entry.result = nil
							entry.bytes = 0
							entry.state.State = "expired"
							entry.state.Error = ErrNoAppInspection.Error()
							entry.expiry = nil
						}
					})
				}
			}
			a.activeAppInspection = ""
			close(entry.done)
			state := entry.state
			a.mu.Unlock()
			if done != nil {
				done(state)
			}
		}()
		progressFn := func(p walk.Progress) {
			value := api.Progress{Phase: "inspecting-app", Path: a.Links.Display(p.Path), Dirs: p.Dirs, Files: p.Files, Bytes: p.Bytes, Problems: p.Problems, ElapsedMs: p.Elapsed.Milliseconds()}
			a.mu.Lock()
			entry.state.Progress = &value
			state := entry.state
			a.mu.Unlock()
			if progress != nil {
				progress(state)
			}
		}
		protection := clean.NewLocationProtection(a.Env.Home(), cfg.Clean.Protect)
		options := apps.InspectionOptions{
			Home: a.Env.Home(), Links: a.Links, Threads: cfg.Scan.Threads,
			SharedLaunchAgents: a.Env.SharedLaunchAgentDirectory(), SystemLaunchDaemons: a.Env.SystemLaunchDaemonDirectory(),
			SystemBrowserLibrary: a.Env.SystemBrowserLibrary(),
			ProtectionReason: func(ctx context.Context, location walk.InspectionLocation) (string, error) {
				match, err := protection.Match(ctx, location.Path(), location.ResolvedPath())
				switch {
				case err != nil:
					return "", err
				case match.Child != "":
					return fmt.Sprintf("Contains %q, which matches your protect rule (%s).", match.Child, match.Pattern), nil
				case match.Contains:
					return "Contains a location on your protect list (" + match.Pattern + ").", nil
				case match.Pattern != "":
					return "On your protect list (" + match.Pattern + ").", nil
				default:
					return "", nil
				}
			},
		}
		if presence != nil {
			var absent apps.AbsentApplication
			var catalogue apps.Catalogue
			absent, catalogue, workErr = observation.VerifyAbsent(ctx, a.Env)
			if workErr != nil {
				return
			}
			absent, workErr = absent.BindOwner(expires, func() error {
				a.mu.Lock()
				defer a.mu.Unlock()
				return a.absentInspectionOwnerLocked(presence, candidate, configStamp)
			})
			if workErr != nil {
				return
			}
			result, workErr = apps.InspectAbsentApplication(ctx, options, absent, catalogue, progressFn)
			return
		}
		bundle, err := apps.ReadBundle(ctx, req.Path)
		if err != nil {
			workErr = err
			return
		}
		if req.ExpectedMetadataRevision != "" && req.ExpectedMetadataRevision != bundle.MetadataRevision {
			workErr = errAppInspectionCatalogueChanged
			return
		}
		catalogue, err := source.Read(ctx)
		if err != nil {
			workErr = err
			return
		}
		result, workErr = apps.InspectApplication(ctx, options, bundle, catalogue, progressFn)
		if workErr == nil {
			workErr = ctx.Err()
		}
	}()
	return initial, nil
}

func (a *App) pruneAppInspectionsLocked() {
	now := a.Env.Now()
	for id, entry := range a.appInspections {
		if id != a.activeAppInspection && !now.Before(entry.state.Expires) {
			if entry.expiry != nil {
				entry.expiry.Stop()
			}
			delete(a.appInspections, id)
		}
	}
	for len(a.appInspections) >= 8 {
		var oldest string
		for id, entry := range a.appInspections {
			if id == a.activeAppInspection {
				continue
			}
			if oldest == "" || entry.state.Created.Before(a.appInspections[oldest].state.Created) {
				oldest = id
			}
		}
		if oldest == "" {
			break
		}
		if entry := a.appInspections[oldest]; entry.expiry != nil {
			entry.expiry.Stop()
		}
		delete(a.appInspections, oldest)
	}
}

func (a *App) limitAppInspectionCacheLocked(keep *appInspectionEntry) {
	for {
		var count int
		var bytes uint64
		var oldest *appInspectionEntry
		for _, entry := range a.appInspections {
			if entry.result == nil {
				continue
			}
			count++
			bytes += entry.bytes
			if entry != keep && (oldest == nil || entry.state.Created.Before(oldest.state.Created)) {
				oldest = entry
			}
		}
		if count <= 3 && bytes <= maxAppInspectionBytes {
			return
		}
		if oldest == nil {
			return
		}
		oldest.result = nil
		if oldest.expiry != nil {
			oldest.expiry.Stop()
			oldest.expiry = nil
		}
		oldest.bytes = 0
		oldest.state.State = "expired"
		oldest.state.Error = ErrNoAppInspection.Error()
	}
}

func (a *App) AppInspection(ctx context.Context, id string, wait bool) (api.AppInspectionState, error) {
	a.mu.Lock()
	entry := a.appInspections[id]
	if entry == nil || !a.Env.Now().Before(entry.state.Expires) {
		a.mu.Unlock()
		return api.AppInspectionState{}, ErrNoAppInspection
	}
	if entry.presence != nil && a.absentInspectionOwnerLocked(entry.presence, entry.candidate, entry.config) != nil {
		a.mu.Unlock()
		return api.AppInspectionState{}, ErrNoAppInspection
	}
	done := entry.done
	a.mu.Unlock()
	if wait {
		select {
		case <-done:
		case <-ctx.Done():
			return api.AppInspectionState{}, ctx.Err()
		}
	}
	a.mu.Lock()
	if a.appInspections[id] != entry || !a.Env.Now().Before(entry.state.Expires) || entry.presence != nil && a.absentInspectionOwnerLocked(entry.presence, entry.candidate, entry.config) != nil {
		a.mu.Unlock()
		return api.AppInspectionState{}, ErrNoAppInspection
	}
	state := entry.state
	result := entry.result
	a.mu.Unlock()
	if result != nil {
		report := result.Summary()
		state.Report = &report
	}
	return state, nil
}

func (a *App) CancelAppInspection(ctx context.Context, id string) (api.AppInspectionState, error) {
	if !validAppInspectionID(id) {
		return api.AppInspectionState{}, ErrNoAppInspection
	}
	a.mu.Lock()
	// A cancel may overtake the start request after its caller is retired.
	// Retain a small nonce tombstone so a late start cannot occupy the worker.
	if a.cancelledAppInspections == nil {
		a.cancelledAppInspections = map[string]time.Time{}
	}
	now := a.Env.Now()
	for key, expires := range a.cancelledAppInspections {
		if !now.Before(expires) {
			delete(a.cancelledAppInspections, key)
		}
	}
	if len(a.cancelledAppInspections) >= 64 {
		var oldest string
		for key, expires := range a.cancelledAppInspections {
			if oldest == "" || expires.Before(a.cancelledAppInspections[oldest]) {
				oldest = key
			}
		}
		delete(a.cancelledAppInspections, oldest)
	}
	a.cancelledAppInspections[id] = now.Add(appInspectionLifetime)
	entry := a.appInspections[id]
	if entry == nil {
		a.mu.Unlock()
		return api.AppInspectionState{ID: id, State: "cancelled", Created: now, Expires: now.Add(appInspectionLifetime)}, nil
	}
	if entry.stop != nil {
		entry.state.State = "cancelling"
		entry.stop()
	} else if entry.result != nil {
		entry.result = nil
		entry.bytes = 0
		entry.state.State = "cancelled"
		if entry.expiry != nil {
			entry.expiry.Stop()
			entry.expiry = nil
		}
	}
	done := entry.done
	a.mu.Unlock()
	select {
	case <-done:
	case <-ctx.Done():
		return api.AppInspectionState{}, ctx.Err()
	}
	return a.AppInspection(ctx, id, false)
}
