package walk

/*
#include "bulk_darwin.h"
*/
import "C"

import (
	"context"
	"os"
	"syscall"
	"unsafe"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func preventMaterialization() { C.ebb_prevent_materialization() }

func visitDirectory(ctx context.Context, _ *os.Root, f *os.File, visit func(DirectoryEntry) error) error {
	// A per-request fixed scratch avoids retaining one entire directory and
	// bounds memory even when clients browse different folders concurrently.
	sc := scratch{attr: make([]byte, attrBufSize), names: make([]byte, attrBufSize), out: make([]C.ebb_entry, maxEntries)}
	wantClone := C.int(1)
	for {
		if err := ctx.Err(); err != nil {
			return err
		}
		var used C.size_t
		n := C.ebb_bulk(C.int(f.Fd()), (*C.char)(unsafe.Pointer(&sc.attr[0])), C.size_t(len(sc.attr)), &sc.out[0], C.int(len(sc.out)), (*C.char)(unsafe.Pointer(&sc.names[0])), C.size_t(len(sc.names)), &used, wantClone)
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
			e := DirectoryEntry{Name: string(sc.names[int(ce.name_off) : int(ce.name_off)+int(ce.name_len)]), Kind: tree.Kind(ce.kind), Alloc: uint64(ce.alloc), Logical: uint64(ce.logical), Ino: uint64(ce.ino), Modified: int64(ce.mtime), Nlink: uint32(ce.nlink), Shared: uint32(ce.ext)&efMayShareBlocks != 0 && (wantClone == 0 || ce.clone_refs != 1)}
			if ce.err != 0 {
				e.Err = syscall.Errno(ce.err)
			}
			if err := visit(e); err != nil {
				return err
			}
		}
	}
}
