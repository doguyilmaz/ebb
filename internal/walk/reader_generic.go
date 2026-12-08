//go:build unix

package walk

import (
	"io"
	"os"
	"syscall"

	"github.com/doguyilmaz/ebb/internal/tree"
)

// genericReader lists a directory with ReadDir and stats each entry: portable
// and the reference the faster platform readers are checked against.
type genericReader struct{}

func (genericReader) readDir(s *Session, j job, b *batch) error {
	if b.budget != nil {
		return readBoundedGeneric(s, j, b)
	}
	path := j.path
	var dirSt syscall.Stat_t
	if err := syscall.Stat(path, &dirSt); err != nil {
		return &os.PathError{Op: "stat", Path: path, Err: err}
	}
	if j.refresh && j.dir != s.t.Root() {
		b.directoryMtime = statFields(&dirSt).mtime
	}
	des, err := os.ReadDir(path)
	if err != nil && len(des) == 0 {
		return err
	}
	var st syscall.Stat_t
	for _, de := range des {
		name := de.Name()
		e := entry{}
		e.nameOff, e.nameLen = b.addName(name)
		if err := syscall.Lstat(childPath(path, []byte(name)), &st); err != nil {
			if errno, ok := err.(syscall.Errno); ok {
				e.err = errno
			} else {
				e.err = syscall.EIO
			}
			b.entries = append(b.entries, e)
			continue
		}
		f := statFields(&st)
		dirDev := statFields(&dirSt).dev
		switch st.Mode & syscall.S_IFMT {
		case syscall.S_IFDIR:
			e.kind = tree.KindDir
			e.mount = f.dev != dirDev
		case syscall.S_IFREG:
			e.kind = tree.KindFile
		case syscall.S_IFLNK:
			e.kind = tree.KindLink
		default:
			e.kind = tree.KindOther
		}
		e.alloc, e.logical, e.nlink, e.ino, e.mtime, e.flags = f.alloc, f.logical, f.nlink, f.ino, f.mtime, f.flags
		b.entries = append(b.entries, e)
	}
	return nil
}

// The bounded inspection path reads small directory chunks instead of first
// allocating an unbounded os.ReadDir result. Normal scan ordering is unchanged.
func readBoundedGeneric(s *Session, j job, b *batch) error {
	f, err := os.OpenFile(j.path, os.O_RDONLY|syscall.O_DIRECTORY|syscall.O_NOFOLLOW, 0)
	if err != nil {
		return err
	}
	defer f.Close()
	fi, err := f.Stat()
	if err != nil {
		return err
	}
	dirDev := statFields(fi.Sys().(*syscall.Stat_t)).dev
	if j.refresh && j.dir != s.t.Root() {
		b.directoryMtime = statFields(fi.Sys().(*syscall.Stat_t)).mtime
	}
	for {
		if err := s.ctx.Err(); err != nil {
			return err
		}
		entries, readErr := f.ReadDir(256)
		for _, de := range entries {
			name := de.Name()
			if err := b.budget.reserve(1, uint64(len(name))); err != nil {
				return err
			}
			e := entry{}
			e.nameOff, e.nameLen = b.addName(name)
			var st syscall.Stat_t
			if err := syscall.Lstat(childPath(j.path, []byte(name)), &st); err != nil {
				if errno, ok := err.(syscall.Errno); ok {
					e.err = errno
				} else {
					e.err = syscall.EIO
				}
				b.entries = append(b.entries, e)
				continue
			}
			fields := statFields(&st)
			switch st.Mode & syscall.S_IFMT {
			case syscall.S_IFDIR:
				e.kind, e.mount = tree.KindDir, fields.dev != dirDev
			case syscall.S_IFREG:
				e.kind = tree.KindFile
			case syscall.S_IFLNK:
				e.kind = tree.KindLink
			default:
				e.kind = tree.KindOther
			}
			e.alloc, e.logical, e.nlink, e.ino, e.mtime, e.flags = fields.alloc, fields.logical, fields.nlink, fields.ino, fields.mtime, fields.flags
			b.entries = append(b.entries, e)
		}
		if readErr == io.EOF {
			return nil
		}
		if readErr != nil {
			return readErr
		}
	}
}

type fields struct {
	dev            uint64
	ino            uint64
	alloc, logical uint64
	nlink          uint32
	mtime          int64
	flags          uint32
}
