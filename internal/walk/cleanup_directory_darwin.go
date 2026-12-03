package walk

import (
	"bytes"
	"context"
	"os"
	"path/filepath"
	"syscall"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/tree"
	"golang.org/x/sys/unix"
)

// CheckCleanupDirectory checks the current metadata of an entire reviewed
// folder before it can be moved or removed as one item.
func CheckCleanupDirectory(ctx context.Context, path string, device, inode uint64) error {
	return checkCleanupDirectory(ctx, path, device, inode, nil, visitDirectoryMetadata)
}

// VisitCleanupNames uses the same identity and storage checks as a whole-folder
// review. Paths are relative to the reviewed folder and include leaf links.
func VisitCleanupNames(ctx context.Context, path string, device, inode uint64, visit func(string) error) error {
	return checkCleanupDirectory(ctx, path, device, inode, visit, visitDirectoryMetadata)
}

func checkCleanupDirectory(ctx context.Context, path string, device, inode uint64,
	onName func(relative string) error,
	visit func(context.Context, *os.File, *scratch, bool, directoryMetadataVisitor) error,
) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	if err := preventMaterialization(); err != nil {
		return err
	}
	// Resolve mount aliases in the parent. The reviewed leaf and all child
	// opens must remain directories and contain no symlink components.
	displayParent := filepath.Dir(path)
	parent, err := filepath.EvalSymlinks(displayParent)
	if err != nil {
		return err
	}
	resolved := filepath.Join(parent, filepath.Base(path))
	flags := openFlags | syscall.O_NONBLOCK
	fd, err := unix.Open(resolved, flags, 0)
	if err != nil {
		return err
	}
	root := os.NewFile(uintptr(fd), path)
	defer root.Close()
	type folder struct {
		relative string
		inode    uint64
	}
	pending := []folder{{relative: ".", inode: inode}}
	var buffers *scratch
	readFolder := func(current folder) error {
		file := root
		if current.relative != "." {
			child, err := unix.Openat(fd, current.relative, flags, 0)
			if err != nil {
				return err
			}
			file = os.NewFile(uintptr(child), filepath.Join(path, current.relative))
			defer file.Close()
		}
		fileDescriptor := int(file.Fd())
		var before, after syscall.Stat_t
		if err := syscall.Fstat(fileDescriptor, &before); err != nil {
			return err
		}
		if uint64(before.Dev) != device || before.Ino != current.inode {
			return syscall.ESTALE
		}
		if before.Flags&sfDataless != 0 {
			return &os.PathError{Op: "check folder", Path: file.Name(), Err: ErrCleanupDirectorySynced}
		}
		if buffers == nil {
			buffers = newDirectoryScratch(attrBufSize)
		}
		if err := visit(ctx, file, buffers, false, func(name []byte, entry DirectoryEntry) error {
			if entry.Err != nil {
				return entry.Err
			}
			if len(name) == 0 || string(name) == "." || string(name) == ".." ||
				!utf8.Valid(name) || bytes.ContainsAny(name, "/\x00") {
				return os.ErrInvalid
			}
			if entry.syncRoot || entry.OnlineOnly {
				return &os.PathError{Op: "check folder", Path: filepath.Join(file.Name(), string(name)), Err: ErrCleanupDirectorySynced}
			}
			if entry.mount {
				return syscall.EXDEV
			}
			if onName != nil {
				if err := onName(filepath.Join(current.relative, string(name))); err != nil {
					return err
				}
			}
			if entry.Kind == tree.KindDir {
				pending = append(pending, folder{filepath.Join(current.relative, string(name)), entry.Ino})
			}
			return nil
		}); err != nil {
			return err
		}
		if err := syscall.Fstat(fileDescriptor, &after); err != nil {
			return err
		}
		if before.Mtimespec != after.Mtimespec || before.Ctimespec != after.Ctimespec || before.Flags != after.Flags {
			return syscall.ESTALE
		}
		return nil
	}
	for len(pending) != 0 {
		if err := ctx.Err(); err != nil {
			return err
		}
		index := len(pending) - 1
		current := pending[index]
		pending[index] = folder{}
		pending = pending[:index]
		if err := readFolder(current); err != nil {
			return err
		}
	}
	current, err := inspectionLocationStat(resolved)
	if err != nil {
		return err
	}
	if current.device != device || current.inode != inode || current.mode&syscall.S_IFMT != syscall.S_IFDIR {
		return syscall.ESTALE
	}
	if current.flags&sfDataless != 0 || current.extended&efIsSyncRoot != 0 {
		return &os.PathError{Op: "check folder", Path: path, Err: ErrCleanupDirectorySynced}
	}
	// The metadata read must use the same no-follow path as the traversal.
	// If the displayed parent was an alias, confirm it still leads there.
	if parent != displayParent {
		currentParent, err := filepath.EvalSymlinks(displayParent)
		if err != nil {
			return err
		}
		if currentParent != parent {
			return syscall.ESTALE
		}
	}
	return ctx.Err()
}
