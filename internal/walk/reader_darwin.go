package walk

/*
#cgo CFLAGS: -O2 -Wall
#include "bulk_darwin.h"
*/
import "C"

import (
	"context"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"unsafe"

	"github.com/doguyilmaz/ebb/internal/tree"
	"golang.org/x/sys/unix"
)

// benchReader overrides the reader in benchmarks.
var benchReader reader

func newReader(kind string) reader {
	if benchReader != nil {
		return benchReader
	}
	if kind == "generic" {
		return genericReader{}
	}
	return newBulkReader()
}

const (
	attrBufSize = 256 << 10
	maxEntries  = 8192
)

type scratch struct {
	attr []byte
	out  []C.ebb_entry
	name []byte   // NUL-terminated child name for openat
	used C.size_t // name bytes returned by the current native batch
}

type bulkReader struct {
	scratchMu sync.Mutex
	// Keep only as many buffers as were needed concurrently. They belong to
	// this reader for the duration of its scan, even when Go runs a GC.
	freeScratch []*scratch
	// noClones is set when the kernel rejects the clone attributes (older
	// macOS); scans then fall back to the basic attribute set.
	noClones  atomic.Bool
	apfsBatch atomic.Bool
}

// oNoFollowAny refuses a symlink anywhere in the path (macOS 11+).
const oNoFollowAny = 0x20000000

func newBulkReader() *bulkReader {
	return &bulkReader{}
}

func (r *bulkReader) takeScratch() *scratch {
	r.scratchMu.Lock()
	if last := len(r.freeScratch) - 1; last >= 0 {
		sc := r.freeScratch[last]
		r.freeScratch[last] = nil
		r.freeScratch = r.freeScratch[:last]
		r.scratchMu.Unlock()
		return sc
	}
	r.scratchMu.Unlock()
	return newDirectoryScratch(smallDirectoryBuffer)
}

func (r *bulkReader) putScratch(sc *scratch) {
	r.scratchMu.Lock()
	r.freeScratch = append(r.freeScratch, sc)
	r.scratchMu.Unlock()
}

const openFlags = syscall.O_RDONLY | syscall.O_DIRECTORY | syscall.O_CLOEXEC | oNoFollowAny

func (sc *scratch) open(s *Session, j job) (int, error) {
	if j.parent == nil && s.boundRoot == nil {
		return syscall.Open(j.path, openFlags, 0)
	}
	parent, name := 0, j.path[strings.LastIndexByte(j.path, '/')+1:]
	if j.parent != nil {
		parent = j.parent.fd
	} else {
		parent = s.boundRoot.fd
		var err error
		name, err = filepath.Rel(s.ioRoot, j.path)
		if err != nil || !filepath.IsLocal(name) {
			return -1, ErrScanRootChanged
		}
	}
	sc.name = append(append(sc.name[:0], name...), 0)
	fd := int(C.ebb_openat(C.int(parent), (*C.char)(unsafe.Pointer(&sc.name[0])), C.int(openFlags)))
	if fd < 0 {
		return -1, syscall.Errno(-fd)
	}
	return fd, nil
}

type bulkWorker struct {
	*bulkReader
	sc *scratch
}

func (r *bulkReader) lease() (reader, func()) {
	sc := r.takeScratch()
	return bulkWorker{r, sc}, func() { r.putScratch(sc) }
}

func (w bulkWorker) readDir(s *Session, j job, b *batch) error {
	return w.readWithScratch(s, j, b, w.sc)
}

func (r *bulkReader) readDir(s *Session, j job, b *batch) error {
	var sc *scratch
	if s.selection != nil {
		// A selected-file inspection creates a short-lived session. Reuse
		// its working storage across inspections; each read owns one buffer.
		sc = largeVisitBuffers.take()
		defer largeVisitBuffers.put(sc)
	} else {
		sc = r.takeScratch()
		defer r.putScratch(sc)
	}
	return r.readWithScratch(s, j, b, sc)
}

func (r *bulkReader) readWithScratch(s *Session, j job, b *batch, sc *scratch) error {
	path := j.path
	fd, err := sc.open(s, j)
	if err != nil {
		return &os.PathError{Op: "open", Path: path, Err: err}
	}
	refresh := j.refresh && j.dir != s.t.Root()
	if s.boundRoot != nil || refresh {
		var st syscall.Stat_t
		err := syscall.Fstat(fd, &st)
		if s.boundRoot != nil && (err != nil || uint64(st.Dev) != s.boundRoot.device || st.Flags&sfDataless != 0) {
			syscall.Close(fd)
			return ErrScanRootChanged
		}
		if err != nil {
			syscall.Close(fd)
			return &os.PathError{Op: "fstat", Path: path, Err: err}
		}
		if refresh {
			b.directoryMtime = statFields(&st).mtime
		}
	}
	if b.foldBelow != 0 && j.dir == s.t.Root() && s.opt.Threads > 1 {
		var fs unix.Statfs_t
		r.apfsBatch.Store(unix.Fstatfs(fd, &fs) == nil && fs.Flags&unix.MNT_LOCAL != 0 && unix.ByteSliceToString(fs.Fstypename[:]) == "apfs")
	}
	hasChildDirectory, err := r.readContext(s.ctx, fd, path, b, sc)
	if err != nil {
		syscall.Close(fd)
		return err
	}
	// Only jobs for subdirectories can use this descriptor after the read.
	if hasChildDirectory {
		if d, ok := s.keep(fd); ok {
			b.fd = d
			return nil
		}
	}
	syscall.Close(fd)
	return nil
}

func (r *bulkReader) read(fd int, path string, b *batch) error {
	sc := r.takeScratch()
	defer r.putScratch(sc)
	_, err := r.readContext(context.Background(), fd, path, b, sc)
	return err
}

func (r *bulkReader) readContext(ctx context.Context, fd int, path string, b *batch, sc *scratch) (bool, error) {
	hasChildDirectory := false
	firstBatch := true
	selective := r.apfsBatch.Load() && b.foldBelow != 0 && b.budget == nil
	for {
		if err := ctx.Err(); err != nil {
			return false, err
		}
		wantClone := C.int(C.EBB_CLONES_BULK)
		if r.noClones.Load() {
			wantClone = C.EBB_CLONES_OFF
		} else if selective {
			wantClone = C.EBB_CLONES_SELECTIVE
		}
		var wantCounts C.int
		if r.apfsBatch.Load() {
			wantCounts = 1
		}
		size := len(sc.attr)
		if firstBatch && wantClone == C.EBB_CLONES_SELECTIVE {
			size = min(size, 8<<10)
		}
		n := C.ebb_bulk(C.int(fd), (*C.char)(unsafe.Pointer(&sc.attr[0])), C.size_t(size),
			&sc.out[0], C.int(len(sc.out)), &sc.used, wantClone, wantCounts)
		if wantCounts != 0 && (n == -C.int(syscall.EINVAL) || n == -C.int(syscall.ENOTSUP)) {
			r.apfsBatch.Store(false)
			selective = false
			continue
		}
		if n == C.EBB_RETRY_DIRECTORY {
			// A second lookup did not match the listing. Restart on the same
			// descriptor and never mix results from the two passes.
			if _, err := syscall.Seek(fd, 0, 0); err != nil {
				return false, &os.PathError{Op: "rewind", Path: path, Err: err}
			}
			b.entries, b.names, b.fullBlocks = b.entries[:0], b.names[:0], nil
			b.folded = smallFiles{}
			hasChildDirectory, selective = false, false
			continue
		}
		if n == -C.int(syscall.EINVAL) && wantClone == C.EBB_CLONES_BULK {
			r.noClones.Store(true)
			continue
		}
		if n < 0 {
			return false, &os.PathError{Op: "getattrlistbulk", Path: path, Err: syscall.Errno(-n)}
		}
		if n == 0 {
			return hasChildDirectory, nil
		}
		firstBatch = false
		if err := b.budget.reserve(uint64(n), uint64(sc.used)); err != nil {
			return false, err
		}
		// A wide directory spans kernel reads. Keep completed records in
		// place instead of copying its entire listing on every slice growth.
		// Keep ordinary directories in one reusable buffer. Once the listing
		// outgrows one block, coalesce short reads to avoid tiny blocks.
		wide := len(b.entries)+int(n) > maxBlockEntries || len(b.fullBlocks) > 0
		if wide && len(b.entries) >= 512 && (int(n) > cap(b.entries)-len(b.entries) || int(sc.used) > cap(b.names)-len(b.names)) {
			b.fullBlocks = append(b.fullBlocks, entryBlock{entries: b.entries, names: b.names})
			b.entries, b.names = nil, nil
		}
		if b.foldBelow == 0 {
			b.entries = slices.Grow(b.entries, int(n))
			b.names = slices.Grow(b.names, int(sc.used))
		}
		shared := 0
		for i := range int(n) {
			ce := &sc.out[i]
			kind := tree.Kind(ce.kind)
			name := sc.attr[uint32(ce.name_off) : uint32(ce.name_off)+uint32(ce.name_len)]
			// Only ordinary single-owner files can be counted without the builder's sharing tables.
			if uint64(ce.alloc) < b.foldBelow && kind == tree.KindFile && ce.err == 0 && ce.nlink == 1 &&
				uint32(ce.flags)&sfDataless == 0 && uint32(ce.ext)&(efMayShareBlocks|efIsSyncRoot) == 0 {
				b.folded.count++
				b.folded.alloc += uint64(ce.alloc)
				b.folded.logical += uint64(ce.logical)
				b.folded.mtime = max(b.folded.mtime, int64(ce.mtime))
				b.folded.markers |= tree.MarkerBit(string(name))
				continue
			}
			// Only names retained past the next kernel read need an owned copy.
			off := uint32(len(b.names))
			if uint32(ce.ext)&efMayShareBlocks != 0 {
				shared++
			}
			b.names = append(b.names, name...)
			hasChildDirectory = hasChildDirectory || kind == tree.KindDir && ce.err == 0 && ce.mount == 0 && uint32(ce.flags)&sfDataless == 0
			b.entries = append(b.entries, entry{
				children: uint32(ce.children), nameOff: off, nameLen: uint16(ce.name_len), kind: kind, mount: ce.mount != 0,
				alloc: uint64(ce.alloc), logical: uint64(ce.logical),
				mtime: int64(ce.mtime), nlink: uint32(ce.nlink), ino: uint64(ce.ino), flags: uint32(ce.flags), ext: uint32(ce.ext),
				cloneID: uint64(ce.clone_id), cloneRefs: uint32(ce.clone_refs),
				err: syscall.Errno(ce.err),
			})
		}
		// Dense clone sets cost fewer lookups with the full attribute set.
		if shared*5 >= int(n) {
			selective = false
		}
		// Amortize larger reads only for workers that encounter very wide
		// directories. Keep the enlarged buffers for the rest of this scan.
		if len(sc.attr) == smallDirectoryBuffer && len(b.entries)+int(b.folded.count) >= 4096 {
			*sc = *newDirectoryScratch(attrBufSize)
		}
	}
}
