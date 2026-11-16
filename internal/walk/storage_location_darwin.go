package walk

/*
#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <sys/resource.h>

static int ebb_storage_policy(void) {
    if (setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES,
        IOPOL_SCOPE_PROCESS, IOPOL_MATERIALIZE_DATALESS_FILES_OFF) != 0) return errno;
    return 0;
}
static int ebb_storage_directory_open(const char *path) {
    int fd = open(path, O_RDONLY | O_DIRECTORY | O_NONBLOCK | O_CLOEXEC | O_NOFOLLOW_ANY);
    return fd < 0 ? -errno : fd;
}
*/
import "C"

import (
	"context"
	"errors"
	"io"
	"os"
	"syscall"
	"unicode/utf8"
	"unsafe"
)

func observeStorageFolder(path string) (StorageFolder, error) {
	// Fail closed if the no-materialization policy could not be established.
	if code := C.ebb_storage_policy(); code != 0 {
		return StorageFolder{}, syscall.Errno(code)
	}
	stamp, err := inspectionLocationStat(path)
	if err != nil {
		return StorageFolder{}, err
	}
	if stamp.mode&syscall.S_IFMT != syscall.S_IFDIR {
		return StorageFolder{}, syscall.ENOTDIR
	}
	return StorageFolder{Device: stamp.device, Inode: stamp.inode,
		Dataless: stamp.flags&sfDataless != 0, SyncRoot: stamp.extended&efIsSyncRoot != 0}, nil
}

func storageFolderNames(ctx context.Context, path string, limit int) ([]string, bool, error) {
	return storageFolderNamesObserved(ctx, path, limit, ObserveStorageFolder)
}

func storageFolderNamesObserved(ctx context.Context, path string, limit int, observe func(context.Context, string) (StorageFolder, error)) ([]string, bool, error) {
	before, err := observe(ctx, path)
	if err != nil {
		return nil, false, err
	}
	if before.Dataless || before.SyncRoot {
		return nil, false, ErrStorageMetadataUnavailable
	}
	name := C.CString(path)
	fd := C.ebb_storage_directory_open(name)
	C.free(unsafe.Pointer(name))
	if fd < 0 {
		return nil, false, syscall.Errno(-fd)
	}
	f := os.NewFile(uintptr(fd), path)
	defer f.Close()
	info, err := f.Stat()
	if err != nil {
		return nil, false, err
	}
	st := info.Sys().(*syscall.Stat_t)
	if uint64(st.Dev) != before.Device || st.Ino != before.Inode || st.Flags&sfDataless != 0 {
		return nil, false, ErrStorageMetadataUnavailable
	}
	// Readdirnames avoids FileInfo fallbacks that would stat each child. The
	// sole extra name determines truncation, independent of directory contents.
	names, err := f.Readdirnames(limit + 1)
	if err != nil && !errors.Is(err, io.EOF) {
		return nil, false, err
	}
	after, err := observe(ctx, path)
	if err != nil {
		return nil, false, err
	}
	if before != after {
		return nil, false, ErrStorageMetadataUnavailable
	}
	truncated := len(names) > limit
	if truncated {
		names = names[:limit]
	}
	for _, name := range names {
		if !utf8.ValidString(name) {
			return nil, false, os.ErrInvalid
		}
	}
	return names, truncated, nil
}
