//go:build !darwin

package walk

import (
	"context"
	"io/fs"
	"os"
	"path/filepath"
	"syscall"
)

func CheckCleanupDirectory(ctx context.Context, _ string, _, _ uint64) error {
	return ctx.Err()
}

func VisitCleanupNames(ctx context.Context, path string, device, inode uint64, visit func(string) error) error {
	root, err := os.OpenRoot(path)
	if err != nil {
		return err
	}
	defer root.Close()
	err = fs.WalkDir(root.FS(), ".", func(relative string, entry fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if err := ctx.Err(); err != nil {
			return err
		}
		info, err := entry.Info()
		if err != nil {
			return err
		}
		stat, ok := info.Sys().(*syscall.Stat_t)
		if !ok || uint64(stat.Dev) != device || info.Mode().Type() != entry.Type() {
			return syscall.ESTALE
		}
		if relative == "." {
			if stat.Ino != inode || !info.IsDir() {
				return syscall.ESTALE
			}
			return nil
		}
		return visit(filepath.FromSlash(relative))
	})
	if err != nil {
		return err
	}
	var current syscall.Stat_t
	if err := syscall.Lstat(path, &current); err != nil {
		return err
	}
	if uint64(current.Dev) != device || current.Ino != inode {
		return syscall.ESTALE
	}
	return ctx.Err()
}
