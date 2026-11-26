//go:build unix && !darwin

package walk

import (
	"context"
	"errors"
	"io"
	"os"
	"syscall"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func preventMaterialization() error { return nil }

func visitBoundDirectory(context.Context, *boundScanRoot, string, func(DirectoryEntry) error) error {
	return ErrScanRootBindingUnsupported
}

func visitDirectory(ctx context.Context, d *os.Root, f *os.File, visit func(DirectoryEntry) error) error {
	for {
		if err := ctx.Err(); err != nil {
			return err
		}
		entries, err := f.ReadDir(256)
		for _, entry := range entries {
			if err := ctx.Err(); err != nil {
				return err
			}
			e := DirectoryEntry{Name: entry.Name()}
			info, statErr := d.Lstat(e.Name)
			e.Err = statErr
			if statErr == nil {
				st := statFields(info.Sys().(*syscall.Stat_t))
				e.Alloc, e.Logical, e.Ino, e.Nlink, e.Modified = st.alloc, st.logical, st.ino, st.nlink, st.mtime
				switch {
				case info.IsDir():
					e.Kind = tree.KindDir
				case info.Mode().IsRegular():
					e.Kind = tree.KindFile
				case info.Mode()&os.ModeSymlink != 0:
					e.Kind = tree.KindLink
				default:
					e.Kind = tree.KindOther
				}
			}
			if err := visit(e); err != nil {
				return err
			}
		}
		if errors.Is(err, io.EOF) {
			return nil
		}
		if err != nil {
			return err
		}
	}
}
