package clean

import (
	"context"
	"errors"
	"fmt"
	"io/fs"
	"path/filepath"
	"strings"
	"syscall"

	"github.com/doguyilmaz/ebb/internal/walk"
)

// gitRefusal says why a folder nobody is known to own must not be deleted for
// good: it holds a .git entry of any type at any depth, or it could not be
// read to rule that out. Bare mirrors have no .git entry and pass.
func gitRefusal(ctx context.Context, path string, info fs.FileInfo) string {
	if !info.IsDir() {
		return ""
	}
	stat, ok := info.Sys().(*syscall.Stat_t)
	if !ok {
		return gitUnreadable
	}
	var found string
	err := walk.VisitCleanupNames(ctx, path, uint64(stat.Dev), stat.Ino, func(relative string) error {
		if strings.EqualFold(filepath.Base(relative), ".git") {
			found = filepath.Dir(relative)
			return fs.SkipAll
		}
		return nil
	})
	switch {
	case found == ".":
		return "This folder is a Git repository, so ebb leaves it alone. Remove it in Browse if you no longer need it."
	case found != "":
		return fmt.Sprintf("This folder holds a Git repository (%s), so ebb leaves it alone. Remove it in Browse if you no longer need it.", found)
	case err != nil && !errors.Is(err, fs.SkipAll):
		return gitUnreadable
	}
	return ""
}

const gitUnreadable = "ebb could not check this folder for Git repositories, so it leaves it alone. Remove it in Browse if you no longer need it."
