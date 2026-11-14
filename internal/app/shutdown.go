package app

import (
	"context"
	"errors"
)

var ErrShuttingDown = errors.New("ebb is closing; reconnect after it starts again")

// BeginShutdown closes admission to scans, duplicate searches, cleanup and
// restore. It cancels owned background scans/searches and returns a channel closed once
// every admitted operation, including its completion callback, has returned.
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
	a.releaseHandoffLocked()
	stopScan, stopDuplicates := a.stop, a.dupes.stop
	go func() {
		a.operations.Wait()
		close(done)
	}()
	return done, stopScan, stopDuplicates
}
