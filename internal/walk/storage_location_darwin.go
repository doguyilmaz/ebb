package walk

/*
#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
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

	"golang.org/x/sys/unix"
)

func observeStorageFolder(path string) (StorageFolder, error) {
	// Fail closed if the no-materialization policy could not be established.
	if err := preventMaterialization(); err != nil {
		return StorageFolder{}, err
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

// ReadLocalMetadataFile reads one small local registration file. Both opens
// refuse aliases anywhere in the path. A new file at the same name, a changed
// version, or an offline/special entry cannot supply a registration.
func ReadLocalMetadataFile(ctx context.Context, path string, limit int64) ([]byte, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if !validStoragePath(path) || limit <= 0 || limit > 1<<20 {
		return nil, os.ErrInvalid
	}
	if err := preventMaterialization(); err != nil {
		return nil, err
	}
	before, err := inspectionLocationStat(path)
	if err != nil {
		return nil, err
	}
	if before.mode&syscall.S_IFMT != syscall.S_IFREG || before.flags&sfDataless != 0 || before.size > limit {
		return nil, os.ErrInvalid
	}
	f, err := os.OpenFile(path, os.O_RDONLY|syscall.O_NONBLOCK|oNoFollowAny, 0)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return nil, syscall.ESTALE
		}
		return nil, err
	}
	defer f.Close()
	var st syscall.Stat_t
	if err := syscall.Fstat(int(f.Fd()), &st); err != nil {
		return nil, err
	}
	if uint64(st.Dev) != before.device || st.Ino != before.inode || st.Mode&syscall.S_IFMT != syscall.S_IFREG || st.Flags&sfDataless != 0 {
		return nil, os.ErrInvalid
	}
	var fs unix.Statfs_t
	if err := unix.Fstatfs(int(f.Fd()), &fs); err != nil {
		return nil, err
	}
	if fs.Flags&unix.MNT_LOCAL == 0 {
		return nil, ErrStorageMetadataUnavailable
	}
	data, err := io.ReadAll(io.LimitReader(f, limit+1))
	if err != nil {
		return nil, err
	}
	after, err := inspectionLocationStat(path)
	if err != nil || before != after || int64(len(data)) != before.size {
		return nil, os.ErrInvalid
	}
	return data, ctx.Err()
}
