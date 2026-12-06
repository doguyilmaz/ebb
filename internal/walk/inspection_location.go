package walk

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"syscall"
	"unicode/utf8"
)

// ErrInspectionMountRoot identifies a request for the entire mounted filesystem.
var ErrInspectionMountRoot = errors.New("a mounted disk itself cannot be an app removal target")

// InspectionLocation records a selected target and every resolved ancestor.
// It is provenance for a private inspection, never deletion authority by itself.
// Private fields deliberately cannot be populated by an API/JSON client.
type InspectionLocation struct {
	path, resolved string
	chain          []inspectionLocationStamp
	parent         bool
}

type inspectionLocationStamp struct {
	location          string
	device, inode     uint64
	mode, flags       uint32
	owner, group      uint32
	extended          uint64
	volume            [16]byte
	mount             bool
	size              int64
	modified, changed int64
}

// ReadInspectionLocation checks native cloud/dataless/mount provenance before
// a selected target is measured. Parent aliases may resolve within the local
// namespace; their resolution and every ancestor identity are bound on reread.
func ReadInspectionLocation(ctx context.Context, path string) (InspectionLocation, error) {
	return readInspectionLocation(ctx, path, inspectionLocationProofStat)
}

// ReadInspectionParent records an available parent namespace for an absent
// child. It permits a containing volume root, follows/binds a parent alias and
// ignores sibling-driven timestamps. It is never a selected removal target.
func ReadInspectionParent(ctx context.Context, path string) (InspectionLocation, error) {
	return readInspectionLocationWithPurpose(ctx, path, inspectionLocationProofStat, true)
}

func inspectionLocationStat(path string) (inspectionLocationStamp, error) {
	return inspectionLocationProofStat(path, false)
}

// VerifyInspectionFileLeaf checks native metadata for a file about to be read
// relative to an already verified directory. The caller owns the directory
// proof and must verify that the opened file still has this identity.
func VerifyInspectionFileLeaf(ctx context.Context, path string, device, inode uint64) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	stamp, err := inspectionLocationStat(path)
	if err != nil {
		return err
	}
	if stamp.device != device || stamp.inode != inode || stamp.mode&syscall.S_IFMT != syscall.S_IFREG ||
		stamp.flags&sfDataless != 0 || stamp.extended&efIsSyncRoot != 0 {
		return errors.New("metadata file changed or is not local")
	}
	return ctx.Err()
}

func readInspectionLocation(ctx context.Context, path string, stat func(string, bool) (inspectionLocationStamp, error)) (InspectionLocation, error) {
	return readInspectionLocationWithPurpose(ctx, path, stat, false)
}

func readInspectionLocationWithPurpose(ctx context.Context, path string, stat func(string, bool) (inspectionLocationStamp, error), parent bool) (InspectionLocation, error) {
	if err := ctx.Err(); err != nil {
		return InspectionLocation{}, err
	}
	if !filepath.IsAbs(path) || filepath.Clean(path) != path || len(path) > 4096 || !utf8.ValidString(path) || strings.ContainsRune(path, 0) {
		return InspectionLocation{}, errors.New("inspection needs a bounded plain absolute path")
	}
	if err := preventMaterialization(); err != nil {
		return InspectionLocation{}, err
	}
	readInfo := os.Lstat
	if parent {
		readInfo = os.Stat
	}
	before, err := readInfo(path)
	if err != nil {
		return InspectionLocation{}, err
	}
	if parent && !before.IsDir() || !before.IsDir() && !before.Mode().IsRegular() {
		return InspectionLocation{}, errors.New("inspect a regular file or folder, not a link or special file")
	}
	leaf := statFields(before.Sys().(*syscall.Stat_t))
	if leaf.flags&sfDataless != 0 {
		return InspectionLocation{}, errors.New("download this location in Finder before inspecting it")
	}
	resolved, err := filepath.EvalSymlinks(path)
	if err != nil {
		return InspectionLocation{}, err
	}
	proof := InspectionLocation{path: path, resolved: resolved, parent: parent}
	seen := map[string]bool{}
	observe := func(current string, first bool) error {
		if err := ctx.Err(); err != nil {
			return err
		}
		if seen[current] {
			return nil
		}
		if len(proof.chain) == 256 {
			return errors.New("inspection path has too many ancestors")
		}
		stamp, err := stat(current, first)
		if err != nil {
			return fmt.Errorf("verify inspection location: %w", err)
		}
		if first && (stamp.device != leaf.dev || stamp.inode != leaf.ino) {
			return errors.New("inspection location changed while opening it")
		}
		if stamp.flags&sfDataless != 0 {
			return errors.New("inspection location has an undownloaded ancestor")
		}
		if stamp.extended&efIsSyncRoot != 0 {
			return errors.New("inside a cloud-synced folder: deleting here deletes it on every device")
		}
		kind := stamp.mode & syscall.S_IFMT
		if kind != syscall.S_IFDIR && (kind != syscall.S_IFREG || !first) {
			return errors.New("inspection ancestry is not made of real folders")
		}
		if first && stamp.mount && !parent {
			return ErrInspectionMountRoot
		}
		if !first || parent {
			// Unrelated siblings can change without changing this target's
			// provenance. Identity, mode, ownership and native flags stay bound.
			stamp.size, stamp.modified, stamp.changed = 0, 0, 0
		}
		stamp.location = current
		proof.chain = append(proof.chain, stamp)
		seen[current] = true
		return nil
	}
	for current := resolved; ; current = filepath.Dir(current) {
		if err := observe(current, current == resolved); err != nil {
			return InspectionLocation{}, err
		}
		if current == "/" {
			break
		}
	}
	// An alias may point out of a synced namespace. Check the displayed
	// ancestors too, rather than losing their flags during full-path resolution.
	for current, steps := filepath.Dir(path), 0; ; current, steps = filepath.Dir(current), steps+1 {
		if err := ctx.Err(); err != nil {
			return InspectionLocation{}, err
		}
		if steps == 256 {
			return InspectionLocation{}, errors.New("inspection alias has too many ancestors")
		}
		if !seen[current] {
			ancestor, err := filepath.EvalSymlinks(current)
			if err != nil {
				return InspectionLocation{}, err
			}
			if err := observe(ancestor, false); err != nil {
				return InspectionLocation{}, err
			}
		}
		if current == "/" {
			break
		}
	}
	after, err := readInfo(path)
	if err != nil || !os.SameFile(before, after) || after.Mode()&os.ModeSymlink != 0 {
		return InspectionLocation{}, errors.New("inspection location changed during its read")
	}
	if current, err := filepath.EvalSymlinks(path); err != nil || current != resolved {
		return InspectionLocation{}, errors.New("inspection alias changed during its read")
	}
	if err := ctx.Err(); err != nil {
		return InspectionLocation{}, err
	}
	return proof, nil
}

func (location InspectionLocation) Path() string         { return location.path }
func (location InspectionLocation) ResolvedPath() string { return location.resolved }

func (location InspectionLocation) Device() uint64 {
	if len(location.chain) == 0 {
		return 0
	}
	return location.chain[0].device
}

func (location InspectionLocation) SameObject(other InspectionLocation) bool {
	return len(location.chain) > 0 && len(other.chain) > 0 &&
		location.chain[0].device == other.chain[0].device &&
		location.chain[0].inode == other.chain[0].inode &&
		location.chain[0].volume == other.chain[0].volume
}

func (location InspectionLocation) MatchesObject(device, inode uint64) bool {
	return len(location.chain) > 0 && location.chain[0].device == device && location.chain[0].inode == inode
}

// Contains includes resolved and displayed ancestry: removing a folder that
// contains a chosen alias would also remove that application path.
func (location InspectionLocation) Contains(other InspectionLocation) bool {
	if len(location.chain) == 0 || len(other.chain) == 0 {
		return false
	}
	if location.Device() == other.Device() && location.chain[0].volume != other.chain[0].volume {
		return false
	}
	for _, ancestor := range other.chain {
		if ancestor.device == location.chain[0].device && ancestor.inode == location.chain[0].inode {
			return true
		}
	}
	return false
}

// RetainedBytes conservatively charges path text even when ancestor strings
// share storage. It is for inspection-cache admission, not process RSS.
func (location InspectionLocation) RetainedBytes() uint64 {
	bytes := uint64(len(location.path) + len(location.resolved) + 128*cap(location.chain))
	for _, stamp := range location.chain {
		bytes += uint64(len(stamp.location))
	}
	return bytes
}

func (location InspectionLocation) Revalidate(ctx context.Context) error {
	if len(location.chain) == 0 {
		return errors.New("inspection location did not come from an owned provenance read")
	}
	var current InspectionLocation
	var err error
	if location.parent {
		current, err = ReadInspectionParent(ctx, location.path)
	} else {
		current, err = ReadInspectionLocation(ctx, location.path)
	}
	if err != nil {
		return err
	}
	if current.resolved != location.resolved || !slices.Equal(current.chain, location.chain) {
		return errors.New("inspection location changed: inspect it again")
	}
	return nil
}
