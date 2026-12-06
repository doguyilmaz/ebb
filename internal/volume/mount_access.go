package volume

import (
	"cmp"
	"path/filepath"
	"slices"
	"strings"
)

// MountAccess is a point-in-time view of explicitly mounted volumes.
// It provides UI hints without opening files or waking a network volume.
type MountAccess struct {
	links  Firmlinks
	mounts []mountAccessEntry
}

type mountAccessEntry struct {
	path     string
	readOnly bool
}

func CurrentMountAccess(links Firmlinks) MountAccess {
	return newMountAccess(links, mounts())
}

func newMountAccess(links Firmlinks, mounted []mount) MountAccess {
	access := MountAccess{links: links}
	var hasReadOnly bool
	for _, entry := range mounted {
		// The sealed macOS root does not describe access through firmlinks.
		if !filepath.IsAbs(entry.on) || entry.on == "/" {
			continue
		}
		access.mounts = append(access.mounts, mountAccessEntry{links.Real(entry.on), entry.rdonly})
		hasReadOnly = hasReadOnly || entry.rdonly
	}
	if !hasReadOnly {
		access.mounts = nil
	}
	slices.SortStableFunc(access.mounts, func(a, b mountAccessEntry) int {
		return cmp.Compare(len(b.path), len(a.path))
	})
	return access
}

func (a MountAccess) ReadOnly(path string) bool {
	if len(a.mounts) == 0 {
		return false
	}
	path = a.links.Real(path)
	for _, entry := range a.mounts {
		if suffix, match := strings.CutPrefix(path, entry.path); match && (suffix == "" || suffix[0] == '/') {
			return entry.readOnly
		}
	}
	return false
}
