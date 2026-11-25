package walk

/*
#include <stdlib.h>
#include "scan_root_darwin.h"
*/
import "C"

import (
	"fmt"
	"syscall"
	"unsafe"
)

func scanRootOpen(path string, metadata bool) (int, error) {
	name := C.CString(path)
	defer C.free(unsafe.Pointer(name))
	mode := C.int(0)
	if metadata {
		mode = 1
	}
	fd := C.ebb_scan_root_open(name, mode)
	if fd < 0 {
		return -1, syscall.Errno(-fd)
	}
	return int(fd), nil
}

func scanRootIdentity(fd int) (string, uint64, error) {
	var value C.ebb_scan_root
	if code := C.ebb_scan_root_stat(C.int(fd), &value); code != 0 {
		return "", 0, syscall.Errno(code)
	}
	volume := C.GoBytes(unsafe.Pointer(&value.volume[0]), 16)
	return fmt.Sprintf("mac1:%x:%x:%x:%x", uint64(value.device), uint64(value.inode), uint32(value.generation), volume), uint64(value.device), nil
}

func captureScanRootIdentity(path string, mounted bool) (string, error) {
	fd, err := scanRootOpen(path, true)
	if err != nil {
		return "", err
	}
	defer syscall.Close(fd)
	if mounted {
		var fs syscall.Statfs_t
		if err := syscall.Fstatfs(fd, &fs); err != nil {
			return "", err
		}
		if len(path) >= len(fs.Mntonname) || fs.Mntonname[len(path)] != 0 {
			return "", ErrScanRootChanged
		}
		for i := range len(path) {
			if byte(fs.Mntonname[i]) != path[i] {
				return "", ErrScanRootChanged
			}
		}
	}
	identity, _, err := scanRootIdentity(fd)
	return identity, err
}

func openBoundScanRoot(path, expected string) (*boundScanRoot, error) {
	if !validStoragePath(path) || len(expected) > 160 {
		return nil, ErrScanRootChanged
	}
	fd, err := scanRootOpen(path, false)
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrScanRootChanged, err)
	}
	identity, device, err := scanRootIdentity(fd)
	if err != nil || identity != expected {
		syscall.Close(fd)
		return nil, ErrScanRootChanged
	}
	return &boundScanRoot{fd: fd, identity: identity, device: device}, nil
}
