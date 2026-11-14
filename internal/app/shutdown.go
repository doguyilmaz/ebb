package app

import "errors"

var ErrShuttingDown = errors.New("ebb is closing; reconnect after it starts again")

// BeginShutdown closes admission to scans, duplicate searches, cleanup and
// restore. It cancels owned background scans/searches and returns a channel closed once
// every admitted operation, including its completion callback, has returned.
// The lifecycle owner waits outside operation callbacks, never from within one.
func (a *App) BeginShutdown() <-chan struct{} {
	a.mu.Lock()
	if a.shutdown != nil {
		done := a.shutdown
		a.mu.Unlock()
		return done
	}
	done := make(chan struct{})
	a.shutdown = done
	stopScan, stopDuplicates := a.stop, a.dupes.stop
	a.mu.Unlock()
	if stopScan != nil {
		stopScan()
	}
	if stopDuplicates != nil {
		stopDuplicates()
	}
	go func() {
		a.operations.Wait()
		close(done)
	}()
	return done
}
