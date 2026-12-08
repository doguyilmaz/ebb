//go:build darwin || linux

package state

import (
	"errors"
	"os"
	"syscall"
)

// ChildFile duplicates the same locked open-file description. ExtraFiles can
// pass it to a fixed controller child without a gap in transition ownership.
func (l *Lease) ChildFile() (*os.File, error) {
	// Dup and CLOEXEC must be indivisible with respect to another goroutine's
	// fork, otherwise an unrelated child can accidentally prolong this lease.
	syscall.ForkLock.RLock()
	defer syscall.ForkLock.RUnlock()
	fd, err := syscall.Dup(int(l.file.Fd()))
	if err != nil {
		return nil, err
	}
	syscall.CloseOnExec(fd)
	return os.NewFile(uintptr(fd), l.file.Name()), nil
}

func AdoptExclusiveLease(path string, fd int) (*Lease, error) {
	if fd < 3 || fd > 1024 {
		return nil, errors.New("invalid transition descriptor")
	}
	syscall.CloseOnExec(fd)
	file := os.NewFile(uintptr(fd), path)
	fail := func(err error) (*Lease, error) { file.Close(); return nil, err }
	opened, err := file.Stat()
	if err != nil {
		return fail(err)
	}
	named, err := os.Lstat(path)
	if err != nil {
		return fail(err)
	}
	var info syscall.Stat_t
	if err := syscall.Fstat(fd, &info); err != nil {
		return fail(err)
	}
	if !opened.Mode().IsRegular() || !os.SameFile(opened, named) || info.Nlink != 1 || info.Uid != uint32(os.Geteuid()) || info.Mode&0o077 != 0 {
		return fail(errors.New("transition descriptor is not this user's private lock file"))
	}
	if err := syscall.Flock(fd, syscall.LOCK_EX|syscall.LOCK_NB); err != nil {
		return fail(err)
	}
	return &Lease{file: file}, nil
}
