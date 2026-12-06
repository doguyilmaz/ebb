package storage

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"syscall"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// DropboxFolders reads the personal and business roots recorded by the desktop
// client. The paths are protection hints, never permission to open or remove them.
func DropboxFolders(ctx context.Context, home string) ([]string, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if !filepath.IsAbs(home) {
		return nil, nil
	}
	directory := filepath.Join(home, ".dropbox")
	folder, err := os.Lstat(directory)
	if errors.Is(err, os.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	if folder.Mode()&os.ModeSymlink != 0 {
		return nil, os.ErrInvalid
	}
	if !folder.IsDir() {
		return nil, nil
	}
	if walk.IsOnlineOnly(folder) {
		return nil, os.ErrInvalid
	}
	// The user's home can itself be reached through a system alias. Bind its
	// physical spelling, but never resolve aliases supplied inside .dropbox.
	physicalHome, err := filepath.EvalSymlinks(home)
	if err != nil {
		return nil, err
	}
	directory = filepath.Join(physicalHome, ".dropbox")
	path := filepath.Join(directory, "info.json")
	data, err := walk.ReadLocalMetadataFile(ctx, path, 64<<10)
	if errors.Is(err, os.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	roots, err := dropboxAccountPaths(data)
	if err != nil {
		return nil, err
	}
	// The client normally records real directories. An alias in a registered path
	// could point at an otherwise unrelated cleanup target. Keep the paths as
	// display hints but suspend removals while their physical scope is unknown.
	for _, root := range roots {
		path := root
		if rel, ok := strings.CutPrefix(root, home+"/"); ok {
			path = filepath.Join(physicalHome, rel)
		}
		if !volume.OnLocalMount(path) {
			continue
		}
		_, err := walk.ObserveStorageFolder(ctx, path)
		if err != nil && !errors.Is(err, os.ErrNotExist) && !errors.Is(err, syscall.ENOTDIR) {
			return roots, err
		}
	}
	return roots, nil
}

func dropboxAccountPaths(data []byte) ([]string, error) {
	if !utf8.Valid(data) {
		return nil, os.ErrInvalid
	}
	var roots []string
	var accounts map[string]json.RawMessage
	if err := json.Unmarshal(data, &accounts); err != nil || accounts == nil {
		return nil, os.ErrInvalid
	}
	for _, key := range []string{"personal", "business"} {
		value, ok := accounts[key]
		if !ok {
			continue
		}
		var account struct{ Path string }
		if err := json.Unmarshal(value, &account); err != nil {
			return nil, os.ErrInvalid
		}
		p := account.Path
		if !filepath.IsAbs(p) || filepath.Clean(p) != p || p == "/" || len(p) > 4096 || strings.ContainsRune(p, 0) {
			return nil, os.ErrInvalid
		}
		if !slices.Contains(roots, p) {
			roots = append(roots, p)
		}
	}
	return roots, nil
}
