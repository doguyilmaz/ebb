package app

import (
	"context"
	"errors"
)

var ErrShuttingDown = errors.New("ebb is closing; reconnect after it starts again")

// BeginShutdown closes admission to scans, duplicate searches, cleanup and
// restore. It cancels owned background scans, searches and change streams. The
// channel closes after admitted operations and change streams finish cleanup.
// The lifecycle owner waits outside operation callbacks, never from within one.
func (a *App) BeginShutdown() <-chan struct{} {
	a.mu.Lock()
	done, stopScan, stopDuplicates := a.beginShutdownLocked()
	a.mu.Unlock()
	if stopScan != nil {
		stopScan()
	}
	if stopDuplicates != nil {
		stopDuplicates()
	}
	return done
}

func (a *App) beginShutdownLocked() (<-chan struct{}, context.CancelFunc, context.CancelFunc) {
	if a.shutdown != nil {
		return a.shutdown, nil, nil
	}
	done := make(chan struct{})
	a.shutdown = done
	if a.stopWatching != nil {
		a.stopWatching()
	} else if a.watch != nil && a.watch.stop != nil {
		a.watch.stop()
	}
	a.watch = nil
	for _, entry := range a.appPresence {
		a.retireAppPresenceLocked(entry)
	}
	a.cancelledAppPresence = nil
	for _, entry := range a.folderSearches {
		if entry.stop != nil {
			entry.stop()
		} else {
			entry.retire("expired")
		}
	}
	a.cancelledFolderSearches = nil
	for _, entry := range a.imageCatalogs {
		if entry.stop != nil {
			entry.stop()
		} else {
			entry.retire("expired")
		}
	}
	a.cancelledImageCatalogs = nil
	if entry := a.appInspections[a.activeAppInspection]; entry != nil && entry.stop != nil {
		entry.stop()
	}
	for _, entry := range a.appInspections {
		if entry.expiry != nil {
			entry.expiry.Stop()
			entry.expiry = nil
		}
		if entry.stop == nil {
			entry.result = nil
			entry.bytes = 0
		}
	}
	for _, entry := range a.plans {
		if !entry.running {
			entry.retirePrivateProofs()
		} else if entry.privateProofExpiry != nil {
			entry.privateProofExpiry.Stop()
			entry.privateProofExpiry = nil
		}
	}
	a.releaseHandoffLocked()
	stopScan, stopDuplicates := a.stop, a.dupes.stop
	go func() {
		a.operations.Wait()
		a.watchers.Wait()
		close(done)
	}()
	return done, stopScan, stopDuplicates
}
