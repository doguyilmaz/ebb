package walk

import (
	"context"
	"os"
	"path/filepath"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/tree"
)

// DirectoryEntry is metadata only: visiting never opens a file's contents.
// Shared blocks and hard links conservatively contribute no reclaimable bytes.
type DirectoryEntry struct {
	Name                string
	Kind                tree.Kind
	Alloc, Logical, Ino uint64
	Modified            int64
	Nlink               uint32
	Shared              bool
	Err                 error
}

func (e DirectoryEntry) Reclaimable() uint64 {
	if e.Nlink > 1 || e.Shared {
		return 0
	}
	return e.Alloc
}

// VisitDirectory streams one directory in bounded batches. Root-relative file
// descriptors prevent a replaced descendant symlink from escaping the scan.
// Entries contain owned values, so callbacks can retain selected entries safely.
func VisitDirectory(ctx context.Context, root, relative string, visit func(DirectoryEntry) error) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	if !filepath.IsLocal(relative) {
		return os.ErrInvalid
	}
	preventMaterialization()
	before, err := os.Lstat(root)
	if err != nil {
		return err
	}
	if !before.IsDir() {
		return os.ErrInvalid
	}
	r, err := os.OpenRoot(root)
	if err != nil {
		return err
	}
	defer r.Close()
	opened, err := r.Stat(".")
	if err != nil {
		return err
	}
	if !os.SameFile(before, opened) {
		return os.ErrInvalid
	}
	d, err := r.OpenRoot(relative)
	if err != nil {
		return err
	}
	defer d.Close()
	f, err := d.Open(".")
	if err != nil {
		return err
	}
	defer f.Close()
	return visitDirectory(ctx, d, f, func(e DirectoryEntry) error {
		if !utf8.ValidString(e.Name) {
			e.Err = os.ErrInvalid
		}
		return visit(e)
	})
}
