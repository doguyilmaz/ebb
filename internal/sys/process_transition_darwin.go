//go:build darwin && cgo

package sys

import (
	"context"
	"errors"
	"syscall"
	"time"
)

type processTransition struct{ fd int }

func observeProcessTransition(pid int) (processTransition, error) {
	syscall.ForkLock.RLock()
	fd, err := syscall.Kqueue()
	if err == nil {
		syscall.CloseOnExec(fd)
	}
	syscall.ForkLock.RUnlock()
	if err != nil {
		return processTransition{}, err
	}
	w := processTransition{fd: fd}
	change := syscall.Kevent_t{Ident: uint64(pid), Filter: syscall.EVFILT_PROC, Flags: syscall.EV_ADD | syscall.EV_ENABLE | syscall.EV_ONESHOT, Fflags: syscall.NOTE_EXEC | syscall.NOTE_EXIT}
	if _, err := syscall.Kevent(fd, []syscall.Kevent_t{change}, nil, nil); err != nil {
		w.close()
		return processTransition{}, err
	}
	return w, nil
}

func (w processTransition) close() { _ = syscall.Close(w.fd) }

func (w processTransition) wait(ctx context.Context, maximum time.Duration) (bool, error) {
	if err := ctx.Err(); err != nil {
		return false, err
	}
	if deadline, ok := ctx.Deadline(); ok && time.Until(deadline) < maximum {
		maximum = time.Until(deadline)
	}
	if maximum <= 0 {
		return false, context.DeadlineExceeded
	}
	timeout := syscall.NsecToTimespec(maximum.Nanoseconds())
	var events [1]syscall.Kevent_t
	n, err := syscall.Kevent(w.fd, nil, events[:], &timeout)
	if err != nil {
		return false, err
	}
	if err := ctx.Err(); err != nil {
		return false, err
	}
	if n == 0 {
		return false, context.DeadlineExceeded
	}
	if events[0].Flags&syscall.EV_ERROR != 0 && events[0].Data != 0 {
		return false, syscall.Errno(events[0].Data)
	}
	if events[0].Fflags&(syscall.NOTE_EXEC|syscall.NOTE_EXIT) == 0 {
		return false, errors.New("process transition was not confirmed")
	}
	return events[0].Fflags&syscall.NOTE_EXIT != 0, nil
}

// Register before rechecking: exec/exit cannot be missed between checking an
// unreadable image and waiting. Timeout remains a refusal, never absence proof.
func processAfterTransition(ctx context.Context, pid int, path []byte) (ProcessIdentity, bool, error) {
	w, err := observeProcessTransition(pid)
	if errors.Is(err, syscall.ESRCH) {
		return ProcessIdentity{}, false, nil
	}
	if err != nil {
		return ProcessIdentity{}, false, err
	}
	defer w.close()
	if identity, ok := processAtInto(pid, path); ok {
		return identity, true, nil
	}
	if errors.Is(syscall.Kill(pid, 0), syscall.ESRCH) {
		return ProcessIdentity{}, false, nil
	}
	exited, err := w.wait(ctx, 100*time.Millisecond)
	if errors.Is(err, syscall.ESRCH) {
		return ProcessIdentity{}, false, nil
	}
	if err != nil {
		return ProcessIdentity{}, false, err
	}
	if identity, ok := processAtInto(pid, path); ok {
		return identity, true, nil
	}
	if exited || errors.Is(syscall.Kill(pid, 0), syscall.ESRCH) {
		return ProcessIdentity{}, false, nil
	}
	return ProcessIdentity{}, false, errors.New("running process image remains unavailable")
}
