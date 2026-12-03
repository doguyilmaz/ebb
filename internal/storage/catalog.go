// Package storage discovers optional source candidates. Its observations never
// authorize traversal, app association, cleanup or removal.
package storage

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"syscall"
	"time"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

const discoveryLimit = 64

const (
	cloudStorageDirectory    = "Library/CloudStorage"
	mobileDocumentsDirectory = "Library/Mobile Documents"
)

var conventionalCloudNames = [...]string{"Dropbox", "Google Drive", "OneDrive", "Box", "Box Sync", "MEGA"}

// CloudProtectionRoots includes the discovery containers and conventional
// locations. The guard keeps them even when a provider's identity is unknown.
func CloudProtectionRoots(home string) []string {
	roots := make([]string, 0, 2+len(conventionalCloudNames))
	roots = append(roots, filepath.Join(home, cloudStorageDirectory), filepath.Join(home, mobileDocumentsDirectory))
	for _, name := range conventionalCloudNames {
		roots = append(roots, filepath.Join(home, name))
	}
	return roots
}

type Catalog struct {
	CheckedAt time.Time `json:"checkedAt"`
	Disks     []Disk    `json:"disks"`
	Folders   []Folder  `json:"folders"`
	Issues    []Issue   `json:"issues"`
	Truncated bool      `json:"truncated"`
}

type Disk struct {
	volume.Disk
	ScanIdentity string `json:"scanIdentity,omitempty"`
}

type Folder struct {
	Name             string       `json:"name"`
	Path             string       `json:"path"`
	Origin           string       `json:"origin"` // file-provider-container, conventional-location or dropbox-account
	State            string       `json:"state"`  // observed, placeholder, unverified
	Reason           string       `json:"reason,omitempty"`
	Observation      *Observation `json:"observation,omitempty"`
	CleanupProtected bool         `json:"cleanupProtected"`
}

// Observation is display-only. Identity is a point-in-time filesystem object,
// not a durable volume UUID or a server-held review/scan token.
type Observation struct {
	Identity       string `json:"identity"`
	NativeSyncRoot bool   `json:"nativeSyncRoot"`
}

type Issue struct {
	Path   string `json:"path"`
	Reason string `json:"reason"`
}

type reader struct {
	observe     func(context.Context, string) (walk.StorageFolder, error)
	names       func(context.Context, string, int) ([]string, bool, error)
	disks       func() []volume.Disk
	now         func() time.Time
	captureDisk func(context.Context, string, [2]int32) (walk.MountedScanRoot, error)
}

// DiscoverDisks observes only mount metadata. It does not inspect cloud folders.
func DiscoverDisks(ctx context.Context) ([]Disk, error) {
	return mountedDisks(ctx, volume.Disks, walk.ObserveMountedScanRoot)
}

func mountedDisks(ctx context.Context, list func() []volume.Disk, capture func(context.Context, string, [2]int32) (walk.MountedScanRoot, error)) ([]Disk, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	disks := list()
	out := make([]Disk, 0, len(disks))
	for _, disk := range disks {
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		entry := Disk{Disk: disk}
		// Leave network volumes for explicit selection, which can prompt for access.
		if !disk.Network && capture != nil {
			if observed, err := capture(ctx, disk.Path, disk.MountID); err == nil {
				entry.ScanIdentity = observed.Identity
				entry.FS, entry.Capacity, entry.Free, entry.ReadOnly = observed.FS, observed.Capacity, observed.Free, observed.ReadOnly
			}
		}
		out = append(out, entry)
	}
	return out, ctx.Err()
}

// Discover inspects fixed conventional paths and at most 64 immediate names in
// ~/Library/CloudStorage. It also checks Dropbox’s documented account locations. It does not enumerate provider
// contents or infer that a conventionally named folder belongs to an app.
// Other custom roots remain available through the explicit chooser.
func Discover(ctx context.Context, home string) (Catalog, error) {
	return discover(ctx, home, reader{observe: walk.ObserveStorageFolder, names: walk.StorageFolderNames,
		disks: volume.Disks, now: time.Now, captureDisk: walk.ObserveMountedScanRoot})
}

func discover(ctx context.Context, home string, r reader) (Catalog, error) {
	if err := ctx.Err(); err != nil {
		return Catalog{}, err
	}
	if !filepath.IsAbs(home) || filepath.Clean(home) != home || len(home) > 3072 || !utf8.ValidString(home) || strings.ContainsRune(home, 0) {
		return Catalog{}, os.ErrInvalid
	}
	disks, err := mountedDisks(ctx, r.disks, r.captureDisk)
	if err != nil {
		return Catalog{}, err
	}
	out := Catalog{CheckedAt: r.now().UTC(), Disks: disks, Folders: []Folder{}, Issues: []Issue{}}
	add := func(path, name, origin string) error {
		if err := ctx.Err(); err != nil {
			return err
		}
		meta, err := r.observe(ctx, path)
		if ctx.Err() != nil {
			return ctx.Err()
		}
		if errors.Is(err, os.ErrNotExist) || errors.Is(err, syscall.ENOTDIR) {
			return nil
		}
		if err != nil && origin == "conventional-location" {
			// This is only a guessed name. An ancestor error can occur before
			// the candidate's existence is known; do not manufacture a folder.
			// Enumerated provider entries have separate name evidence and may
			// remain visible below as unverified, never selectable observations.
			out.Issues = append(out.Issues, Issue{Path: path, Reason: reason(err)})
			return nil
		}
		item := Folder{Name: name, Path: path, Origin: origin, State: "unverified", CleanupProtected: true}
		if err != nil {
			item.Reason = reason(err)
		} else {
			item.State = "observed"
			if meta.Dataless {
				item.State = "placeholder"
			}
			item.Observation = &Observation{Identity: fmt.Sprintf("%x:%x", meta.Device, meta.Inode), NativeSyncRoot: meta.SyncRoot}
		}
		out.Folders = append(out.Folders, item)
		return nil
	}
	container := filepath.Join(home, cloudStorageDirectory)
	names, truncated, err := r.names(ctx, container, discoveryLimit)
	if ctx.Err() != nil {
		return Catalog{}, ctx.Err()
	}
	if err != nil {
		if !errors.Is(err, os.ErrNotExist) {
			out.Issues = append(out.Issues, Issue{Path: container, Reason: reason(err)})
		}
	} else {
		out.Truncated = truncated || len(names) > discoveryLimit
		// Keep the bound even if a future platform reader returns too many names.
		for _, name := range names[:min(len(names), discoveryLimit)] {
			if !utf8.ValidString(name) || name == "." || name == ".." || name == "" || strings.ContainsAny(name, "/\x00") {
				out.Issues = append(out.Issues, Issue{Path: container, Reason: "invalid-entry"})
				continue
			}
			if err := add(filepath.Join(container, name), name, "file-provider-container"); err != nil {
				return Catalog{}, err
			}
		}
	}
	if err := add(filepath.Join(home, mobileDocumentsDirectory, "com~apple~CloudDocs"), "iCloud Drive", "conventional-location"); err != nil {
		return Catalog{}, err
	}
	for _, name := range conventionalCloudNames {
		if err := add(filepath.Join(home, name), name, "conventional-location"); err != nil {
			return Catalog{}, err
		}
	}
	registered, err := DropboxFolders(ctx, home)
	if err != nil {
		out.Issues = append(out.Issues, Issue{Path: filepath.Join(home, ".dropbox", "info.json"), Reason: reason(err)})
	}
	for _, path := range registered {
		if slices.ContainsFunc(out.Folders, func(item Folder) bool { return item.Path == path }) {
			continue
		}
		// Offline and network roots stay protected by name without opening them.
		if volume.OnLocalMount(path) {
			if err := add(path, filepath.Base(path), "dropbox-account"); err != nil {
				return Catalog{}, err
			}
		}
	}
	if err := ctx.Err(); err != nil {
		return Catalog{}, err
	}
	slices.SortFunc(out.Folders, func(a, b Folder) int { return strings.Compare(a.Path, b.Path) })
	return out, nil
}

func reason(err error) string {
	switch {
	case errors.Is(err, os.ErrPermission):
		return "permission-required"
	case errors.Is(err, syscall.ELOOP):
		return "alias-not-followed"
	default:
		return "metadata-unavailable"
	}
}
