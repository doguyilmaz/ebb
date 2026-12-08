//go:build darwin || linux

package state

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"syscall"
)

// TryLease never waits for another owner. O_NOFOLLOW and O_NONBLOCK prevent
// an unexpected symlink or special file from redirecting or blocking startup.
func TryLease(path string) (*Lease, error) {
	return tryLease(path, syscall.LOCK_EX)
}

// TrySharedLease lets ordinary work coexist while a service transition takes
// exclusive ownership of the same file across stop/start and rollback.
func TrySharedLease(path string) (*Lease, error) {
	return tryLease(path, syscall.LOCK_SH)
}

func tryLease(path string, mode int) (*Lease, error) {
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return nil, err
	}
	fd, err := syscall.Open(path, syscall.O_RDWR|syscall.O_CREAT|syscall.O_CLOEXEC|syscall.O_NOFOLLOW|syscall.O_NONBLOCK, 0o600)
	if err != nil {
		return nil, err
	}
	file := os.NewFile(uintptr(fd), path)
	fail := func(err error) (*Lease, error) { file.Close(); return nil, err }
	var st syscall.Stat_t
	if err := syscall.Fstat(fd, &st); err != nil {
		return fail(err)
	}
	if st.Mode&syscall.S_IFMT != syscall.S_IFREG || st.Nlink != 1 || st.Uid != uint32(os.Geteuid()) || st.Mode&0o077 != 0 {
		return fail(fmt.Errorf("state lease must be a private regular file owned by this user"))
	}
	if err := syscall.Flock(fd, mode|syscall.LOCK_NB); err != nil {
		if errors.Is(err, syscall.EWOULDBLOCK) || errors.Is(err, syscall.EAGAIN) {
			return fail(ErrLeaseBusy)
		}
		return fail(err)
	}
	opened, err := file.Stat()
	if err != nil {
		return fail(err)
	}
	named, err := os.Lstat(path)
	if err != nil {
		return fail(err)
	}
	if !os.SameFile(opened, named) {
		return fail(errors.New("state lease was replaced while opening"))
	}
	return &Lease{file: file}, nil
}
