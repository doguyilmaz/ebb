package walk

/*
#include <stdlib.h>
#include "scan_root_darwin.h"
*/
import "C"

import (
	"errors"
	"fmt"
	"os"
	"syscall"
	"unsafe"

	"golang.org/x/sys/unix"
)

func scanRootOpen(path string, metadata bool) (int, error) {
	if err := preventMaterialization(); err != nil {
		return -1, fmt.Errorf("%w: %w", ErrStorageMetadataUnavailable, err)
	}
	name := C.CString(path)
	defer C.free(unsafe.Pointer(name))
	mode := C.int(0)
	if metadata {
		mode = 1
	}
	fd := C.ebb_scan_root_open(name, mode)
	if fd < 0 {
		return -1, scanRootAccessError(syscall.Errno(-fd))
	}
	return int(fd), nil
}

func scanRootAccessError(err error) error {
	if errors.Is(err, os.ErrPermission) {
		return fmt.Errorf("%w: %w", ErrScanRootAccessDenied, err)
	}
	return err
}

func scanRootIdentity(fd int) (string, uint64, error) {
	var value C.ebb_scan_root
	switch code := C.ebb_scan_root_stat(C.int(fd), &value); code {
	case 0:
	case C.EBB_SCAN_ROOT_DATALESS:
		return "", 0, ErrScanRootDataless
	case C.EBB_SCAN_ROOT_NO_VOLUME_ID:
		return "", 0, ErrScanRootNoVolumeID
	default:
		return "", 0, scanRootAccessError(syscall.Errno(code))
	}
	volume := C.GoBytes(unsafe.Pointer(&value.volume[0]), 16)
	return fmt.Sprintf("mac1:%x:%x:%x:%x", uint64(value.device), uint64(value.inode), uint32(value.generation), volume), uint64(value.device), nil
}

func captureScanRoot(path string, mountID *[2]int32) (MountedScanRoot, error) {
	var value MountedScanRoot
	fd, err := scanRootOpen(path, true)
	if err != nil {
		return value, err
	}
	defer syscall.Close(fd)
	if mountID != nil {
		var fs unix.Statfs_t
		if err := unix.Fstatfs(fd, &fs); err != nil {
			return value, scanRootAccessError(err)
		}
		if fs.Fsid.Val != *mountID || unix.ByteSliceToString(fs.Mntonname[:]) != path ||
			fs.Flags&unix.MNT_LOCAL == 0 || fs.Flags&unix.MNT_DONTBROWSE != 0 && path != "/System/Volumes/Data" {
			return value, ErrScanRootChanged
		}
		value.FS = unix.ByteSliceToString(fs.Fstypename[:])
		value.Capacity = fs.Blocks * uint64(fs.Bsize)
		value.Free = fs.Bavail * uint64(fs.Bsize)
		value.ReadOnly = fs.Flags&unix.MNT_RDONLY != 0
	}
	value.Identity, _, err = scanRootIdentity(fd)
	return value, err
}

func openBoundScanRoot(path, expected string) (*boundScanRoot, error) {
	if !validStoragePath(path) || len(expected) > 160 {
		return nil, ErrScanRootChanged
	}
	fd, err := scanRootOpen(path, false)
	if err != nil {
		// A provider can refuse the directory read before fstat can report
		// that the selected folder is online only. Retry metadata only.
		if _, reason := captureScanRoot(path, nil); hasSpecificScanRootReason(reason) {
			return nil, rejectedScanRoot(reason)
		}
		if hasSpecificScanRootReason(err) {
			return nil, rejectedScanRoot(err)
		}
		return nil, fmt.Errorf("%w: %v", ErrScanRootChanged, err)
	}
	identity, device, err := scanRootIdentity(fd)
	if err != nil {
		syscall.Close(fd)
		return nil, rejectedScanRoot(err)
	}
	if identity != expected {
		syscall.Close(fd)
		return nil, ErrScanRootChanged
	}
	return &boundScanRoot{fd: fd, identity: identity, device: device}, nil
}

func (r *boundScanRoot) openFile(relative string) (*os.File, error) {
	const flags = syscall.O_RDONLY | syscall.O_CLOEXEC | syscall.O_NONBLOCK | oNoFollowAny
	fd, err := unix.Openat(r.fd, relative, flags, 0)
	if err != nil {
		return nil, err
	}
	var st syscall.Stat_t
	err = syscall.Fstat(fd, &st)
	if err == nil && (uint64(st.Dev) != r.device || st.Flags&sfDataless != 0 || st.Mode&syscall.S_IFMT != syscall.S_IFREG) {
		err = os.ErrInvalid
	}
	if err != nil {
		syscall.Close(fd)
		return nil, err
	}
	return os.NewFile(uintptr(fd), relative), nil
}
