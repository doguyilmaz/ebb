package walk

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"syscall"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/tree"
)

// ErrCleanupDirectorySynced means a whole-folder action may affect synced children.
var ErrCleanupDirectorySynced = errors.New("folder contains a sync boundary or online-only entry")

// DirectoryEntry is metadata only: visiting never opens a file's contents.
// Shared blocks and hard links conservatively contribute no reclaimable bytes.
type DirectoryEntry struct {
	Name                string
	Kind                tree.Kind
	Alloc, Logical, Ino uint64
	Modified            int64
	Nlink               uint32
	Shared              bool
	OnlineOnly          bool
	mount               bool
	syncRoot            bool
	Err                 error
}

func (e DirectoryEntry) Reclaimable() uint64 {
	if e.OnlineOnly || e.Nlink > 1 || e.Shared {
		return 0
	}
	return e.Alloc
}

// IsOnlineOnly checks the leaf's native flag using existing stat metadata.
func IsOnlineOnly(info os.FileInfo) bool {
	st, ok := info.Sys().(*syscall.Stat_t)
	return ok && statFields(st).flags&sfDataless != 0
}

// ObserveOnlineOnly reports positive metadata evidence without opening the
// item or requesting that the provider download it.
func ObserveOnlineOnly(ctx context.Context, path string) bool {
	if runtime.GOOS != "darwin" || ctx.Err() != nil || !validStoragePath(path) || preventMaterialization() != nil {
		return false
	}
	info, err := os.Lstat(path)
	return err == nil && IsOnlineOnly(info)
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
	if err := preventMaterialization(); err != nil {
		return err
	}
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
	return visitDirectory(ctx, d, f, validDirectoryEntries(visit))
}

// VisitBoundDirectory opens the saved root by filesystem identity and walks
// relative to its descriptor. A root change takes precedence over a visitor's
// early exit, so the caller cannot publish live rows from a retired source.
func VisitBoundDirectory(ctx context.Context, root, relative, expected string, visit func(DirectoryEntry) error) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	if !filepath.IsLocal(relative) {
		return os.ErrInvalid
	}
	bound, err := openBoundScanRoot(root, expected)
	if err != nil {
		return err
	}
	defer bound.close()
	err = visitBoundDirectory(ctx, bound, relative, validDirectoryEntries(visit))
	if bindingErr := bound.validate(ctx, root); bindingErr != nil {
		return bindingErr
	}
	return err
}

func validDirectoryEntries(visit func(DirectoryEntry) error) func(DirectoryEntry) error {
	return func(e DirectoryEntry) error {
		if !utf8.ValidString(e.Name) {
			e.Err = os.ErrInvalid
		}
		return visit(e)
	}
}
