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
	Name        string       `json:"name"`
	Path        string       `json:"path"`
	Origin      string       `json:"origin"` // file-provider-container or conventional-location
	State       string       `json:"state"`  // observed, placeholder, unverified
	Reason      string       `json:"reason,omitempty"`
	Observation *Observation `json:"observation,omitempty"`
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
	captureDisk func(context.Context, string) (string, error)
}

// Discover inspects fixed conventional paths and at most 64 immediate names in
// ~/Library/CloudStorage. It does not read provider databases, enumerate provider
// contents or infer that a conventionally named folder belongs to an app.
// Custom roots remain an explicit chooser task, not a recursive home search.
func Discover(ctx context.Context, home string) (Catalog, error) {
	return discover(ctx, home, reader{observe: walk.ObserveStorageFolder, names: walk.StorageFolderNames,
		disks: volume.Disks, now: time.Now, captureDisk: walk.CaptureMountedScanRootIdentity})
}

func discover(ctx context.Context, home string, r reader) (Catalog, error) {
	if err := ctx.Err(); err != nil {
		return Catalog{}, err
	}
	if !filepath.IsAbs(home) || filepath.Clean(home) != home || len(home) > 3072 || !utf8.ValidString(home) || strings.ContainsRune(home, 0) {
		return Catalog{}, os.ErrInvalid
	}
	disks := r.disks()
	out := Catalog{CheckedAt: r.now().UTC(), Disks: make([]Disk, 0, len(disks)), Folders: []Folder{}, Issues: []Issue{}}
	for _, disk := range disks {
		entry := Disk{Disk: disk}
		// The mount list comes from nonblocking metadata. Leave network
		// volumes for explicit folder selection, which can prompt for access.
		if !disk.Network && r.captureDisk != nil {
			identity, err := r.captureDisk(ctx, disk.Path)
			if ctx.Err() != nil {
				return Catalog{}, ctx.Err()
			}
			if err == nil {
				entry.ScanIdentity = identity
			}
		}
		out.Disks = append(out.Disks, entry)
	}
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
		item := Folder{Name: name, Path: path, Origin: origin, State: "unverified"}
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
	container := filepath.Join(home, "Library", "CloudStorage")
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
	for _, candidate := range []struct{ relative, name string }{
		{"Library/Mobile Documents/com~apple~CloudDocs", "iCloud Drive"},
		{"Dropbox", "Dropbox"}, {"Google Drive", "Google Drive"},
		{"OneDrive", "OneDrive"}, {"Box", "Box"}, {"Box Sync", "Box Sync"},
		{"MEGA", "MEGA"},
	} {
		if err := add(filepath.Join(home, candidate.relative), candidate.name, "conventional-location"); err != nil {
			return Catalog{}, err
		}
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
