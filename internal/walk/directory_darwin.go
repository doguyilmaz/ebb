package walk

/*
#include "bulk_darwin.h"
*/
import "C"

import (
	"context"
	"fmt"
	"os"
	"syscall"
	"unsafe"

	"github.com/doguyilmaz/ebb/internal/tree"
	"golang.org/x/sys/unix"
)

var preventMaterialization = disableMaterialization

const smallDirectoryBuffer = 64 << 10

// Reads do not wait for other readers. Retain only a few idle buffers even
// after an unusually wide or concurrent inspection.
var smallVisitBuffers = directoryBuffers{smallDirectoryBuffer, make(chan *scratch, 1)}
var largeVisitBuffers = directoryBuffers{attrBufSize, make(chan *scratch, 2)}

type directoryBuffers struct {
	size int
	idle chan *scratch
}

func (p directoryBuffers) take() *scratch {
	select {
	case sc := <-p.idle:
		return sc
	default:
		return newDirectoryScratch(p.size)
	}
}

func (p directoryBuffers) put(sc *scratch) {
	select {
	case p.idle <- sc:
	default:
	}
}

func disableMaterialization() error {
	if code := C.ebb_prevent_materialization(); code != 0 {
		return fmt.Errorf("verify automatic cloud downloads are disabled: %w", syscall.Errno(code))
	}
	return nil
}

func visitBoundDirectory(ctx context.Context, root *boundScanRoot, relative string, visit func(DirectoryEntry) error) error {
	fd, err := unix.Openat(root.fd, relative, openFlags|syscall.O_NONBLOCK, 0)
	if err != nil {
		return &os.PathError{Op: "open relative to scan location", Path: relative, Err: err}
	}
	f := os.NewFile(uintptr(fd), relative)
	defer f.Close()
	var st syscall.Stat_t
	if err := syscall.Fstat(fd, &st); err != nil {
		return err
	}
	if uint64(st.Dev) != root.device || st.Flags&sfDataless != 0 {
		return ErrScanRootChanged
	}
	return readDirectoryEntries(ctx, f, st.Size, visit)
}

func visitDirectory(ctx context.Context, _ *os.Root, f *os.File, visit func(DirectoryEntry) error) error {
	var info syscall.Stat_t
	if err := syscall.Fstat(int(f.Fd()), &info); err != nil {
		return err
	}
	if info.Flags&sfDataless != 0 {
		return ErrStorageMetadataUnavailable
	}
	return readDirectoryEntries(ctx, f, info.Size, visit)
}

func readDirectoryEntries(ctx context.Context, f *os.File, directorySize int64, visit func(DirectoryEntry) error) error {
	// Directory size is only a hint. A filesystem that reports no size
	// keeps the full buffer, and each read still continues through EOF.
	pool := &largeVisitBuffers
	if directorySize > 0 && directorySize <= 4<<10 {
		pool = &smallVisitBuffers
	}
	sc := pool.take()
	defer pool.put(sc)
	return visitDirectoryMetadata(ctx, f, sc, true, func(name []byte, entry DirectoryEntry) error {
		entry.Name = string(name)
		return visit(entry)
	})
}

func newDirectoryScratch(size int) *scratch {
	// Reserve the same output slots per attribute byte at either batch size.
	return &scratch{attr: make([]byte, size), names: make([]byte, size), out: make([]C.ebb_entry, size*maxEntries/attrBufSize)}
}

// Name bytes are borrowed for the duration of the callback.
type directoryMetadataVisitor func(name []byte, entry DirectoryEntry) error

func visitDirectoryMetadata(ctx context.Context, f *os.File, sc *scratch, readClones bool, visit directoryMetadataVisitor) error {
	var wantClone C.int
	if readClones {
		wantClone = 1
	}
	for {
		if err := ctx.Err(); err != nil {
			return err
		}
		n := C.ebb_bulk(C.int(f.Fd()), (*C.char)(unsafe.Pointer(&sc.attr[0])), C.size_t(len(sc.attr)), &sc.out[0], C.int(len(sc.out)), (*C.char)(unsafe.Pointer(&sc.names[0])), C.size_t(len(sc.names)), &sc.used, wantClone, 0)
		if n == -C.int(syscall.EINVAL) && wantClone == 1 {
			wantClone = 0
			continue
		}
		if n < 0 {
			return &os.PathError{Op: "getattrlistbulk", Path: f.Name(), Err: syscall.Errno(-n)}
		}
		if n == 0 {
			return nil
		}
		for i := range int(n) {
			if err := ctx.Err(); err != nil {
				return err
			}
			ce := &sc.out[i]
			e := DirectoryEntry{Kind: tree.Kind(ce.kind), Alloc: uint64(ce.alloc), Logical: uint64(ce.logical), Ino: uint64(ce.ino), Modified: int64(ce.mtime), Nlink: uint32(ce.nlink), Shared: uint32(ce.ext)&efMayShareBlocks != 0 && (wantClone == 0 || ce.clone_refs != 1)}
			e.mount = ce.mount != 0
			e.OnlineOnly = uint32(ce.flags)&sfDataless != 0
			e.syncRoot = uint32(ce.ext)&efIsSyncRoot != 0
			if ce.err != 0 {
				e.Err = syscall.Errno(ce.err)
			}
			start := int(ce.name_off)
			name := sc.names[start : start+int(ce.name_len)]
			if err := visit(name, e); err != nil {
				return err
			}
		}
		// Some filesystems underreport directory size. If a small batch
		// already holds many entries or long names, widen subsequent reads.
		if len(sc.attr) == smallDirectoryBuffer && (n >= 256 || sc.used >= smallDirectoryBuffer/2) {
			sc = largeVisitBuffers.take()
			defer largeVisitBuffers.put(sc)
		}
	}
}
