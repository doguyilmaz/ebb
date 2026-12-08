package clean

import (
	"context"
	"errors"
	"fmt"
	"io/fs"
	"path/filepath"
	"strings"
	"syscall"

	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// unownedRefusal says why a folder no known tool keeps must not be deleted
// for good. path has no symlink in it; lsof names the same folder by its
// firmlink spelling, so both are matched.
func unownedRefusal(ctx context.Context, env sys.Env, links volume.Firmlinks, path string, info fs.FileInfo, open *openFiles) string {
	if why := gitRefusal(ctx, path, info); why != "" {
		return why
	}
	command, used := open.userOf(ctx, env, path, links.Display(path))
	switch {
	case !used:
		return ""
	case command == "":
		command = "A running process"
	}
	if info.IsDir() {
		return command + " has files open in this folder, so ebb leaves it alone. It can be cleaned once that process is no longer running."
	}
	return command + " has this file open, so ebb leaves it alone. It can be cleaned once that process is no longer running."
}

// gitRefusal refuses a .git entry of any type at any depth and a folder that
// could not be read to rule one out. Bare mirrors have no .git entry and pass.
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
