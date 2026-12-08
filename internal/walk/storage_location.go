package walk

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"unicode/utf8"
)

// StorageFolder is an observation for a source chooser, not inspection
// provenance or permission to scan/remove anything. SyncRoot=false describes
// this directory's native flag; it does not mean its contents are unsynced.
type StorageFolder struct {
	Device, Inode uint64
	Dataless      bool
	SyncRoot      bool
}

var ErrStorageMetadataUnavailable = errors.New("native storage metadata unavailable")

func validStoragePath(path string) bool {
	return filepath.IsAbs(path) && filepath.Clean(path) == path && len(path) <= 4096 &&
		utf8.ValidString(path) && !strings.ContainsRune(path, 0)
}

// ObserveStorageFolder reads native directory metadata without opening file
// contents or resolving symlink aliases. Unavailable metadata stays unknown.
func ObserveStorageFolder(ctx context.Context, path string) (StorageFolder, error) {
	if err := ctx.Err(); err != nil {
		return StorageFolder{}, err
	}
	if !validStoragePath(path) {
		return StorageFolder{}, os.ErrInvalid
	}
	value, err := observeStorageFolder(path)
	if cancelErr := ctx.Err(); cancelErr != nil {
		return StorageFolder{}, cancelErr
	}
	return value, err
}

// StorageFolderNames lists only a discovery container's immediate names. It
// refuses a dataless or native sync root and never descends into its children.
// The limit bounds entries visited, including files and symlinks. A caller must
// observe each candidate separately; names alone establish no provider identity.
func StorageFolderNames(ctx context.Context, path string, limit int) ([]string, bool, error) {
	if err := ctx.Err(); err != nil {
		return nil, false, err
	}
	if !validStoragePath(path) || limit < 1 || limit > 256 {
		return nil, false, os.ErrInvalid
	}
	return storageFolderNames(ctx, path, limit)
}
