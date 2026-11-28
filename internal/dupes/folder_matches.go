package dupes

import (
	"context"
	"errors"
	"fmt"
	"path/filepath"
	"slices"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// This report cannot be passed to the legacy disk-scan removal path. Review
// needs the live FolderMatches owner and its unexported provenance, not JSON.
const OwnedFolderVerification = "owned-folder-v1"

type FolderMatches struct {
	result   Result
	location walk.InspectionLocation
	parents  map[string]walk.InspectionLocation
}

// Find performs exact sampled/full content matching on this private inventory.
// It never publishes duplicates.json or modifies the application's disk scan.
func (i *FolderInventory) Find(ctx context.Context, minSize uint64, referencePath string, progress func(Progress)) (*FolderMatches, error) {
	if err := i.Revalidate(ctx); err != nil {
		return nil, err
	}
	ctx, cancel := context.WithCancelCause(ctx)
	defer cancel(nil)
	reader := &folderReader{root: i.location, cancel: cancel, parents: map[string]walk.InspectionLocation{}}
	reference := tree.None
	read := reader.read
	minSize = max(minSize, 1<<20)
	if i.reference != nil {
		if referencePath != i.reference.path {
			return nil, ErrReferenceUnavailable
		}
		if err := i.reference.verify(ctx); err != nil {
			return nil, err
		}
	}
	if referencePath != "" {
		id, ok := i.tree.Lookup(referencePath)
		if !ok || i.tree.Node(id).Kind != tree.KindFile {
			return nil, ErrReferenceUnavailable
		}
		reference = id
		minSize = 1 << 20
		if i.reference != nil {
			minSize = min(minSize, uint64(i.reference.stamp.Size))
			// The content read must match this same observation even when a
			// replacement kept the logical size unchanged during discovery.
			read = func(ctx context.Context, c *cand, sampled bool, buffer *digestBuffer) (string, error) {
				if c.id == id {
					c.stamp = &i.reference.stamp
				}
				return reader.read(ctx, c, sampled, buffer)
			}
		}
	}
	result, err := findWithReader(ctx, i.tree, volume.Firmlinks{}, i.tree.Root(), minSize, reference, progress, read)
	if cause := context.Cause(ctx); cause != nil {
		return nil, cause
	}
	if err != nil {
		return nil, err
	}
	if err := i.Revalidate(ctx); err != nil {
		return nil, err
	}
	if i.reference != nil {
		if err := i.reference.verify(ctx); err != nil {
			return nil, err
		}
	}
	parents := make(map[string]walk.InspectionLocation)
	for _, group := range result.Groups {
		for _, copy := range group.Copies {
			parent := filepath.Dir(copy.Path)
			proof, ok := reader.parents[parent]
			if !ok {
				return nil, errChanged
			}
			if _, checked := parents[parent]; !checked {
				if err := proof.Revalidate(ctx); err != nil {
					return nil, err
				}
				parents[parent] = proof
			}
			if copy.Stamp == nil || copy.Stamp.Check(copy.Path) != nil {
				return nil, errChanged
			}
		}
	}
	result.Verification = OwnedFolderVerification
	// Content copies and their location proofs are sufficient from here on.
	// Do not keep the potentially much larger discovery tree alive in a cache.
	return &FolderMatches{result: result, location: i.location, parents: parents}, nil
}

// Snapshot returns display data with no mutable aliases into the owner.
func (m *FolderMatches) Snapshot() Result {
	result := m.result
	result.Groups = slices.Clone(result.Groups)
	for n := range result.Groups {
		result.Groups[n].Copies = slices.Clone(result.Groups[n].Copies)
		for j := range result.Groups[n].Copies {
			if stamp := result.Groups[n].Copies[j].Stamp; stamp != nil {
				copy := *stamp
				result.Groups[n].Copies[j].Stamp = &copy
			}
		}
	}
	return result
}

// RetainedBytes is a conservative cache-admission estimate, not process RSS.
func (m *FolderMatches) RetainedBytes() uint64 {
	if m == nil {
		return 0
	}
	bytes := m.location.RetainedBytes() + 256
	for parent, proof := range m.parents {
		bytes += uint64(len(parent)) + proof.RetainedBytes() + 128
	}
	bytes += uint64(len(m.result.Root)+len(m.result.ReferencePath)+len(m.result.Verification)) + uint64(cap(m.result.Groups))*80
	for _, group := range m.result.Groups {
		bytes += uint64(len(group.Hash)) + uint64(cap(group.Copies))*64
		for _, copy := range group.Copies {
			bytes += uint64(len(copy.Path)) + 80
		}
	}
	return bytes
}

// RevalidateSelection checks exactly one keeper per selected group. It grants
// no execution authority: a future review owner must derive targets itself and
// repeat these checks at execution, with existing approval/Trash safeguards.
func (m *FolderMatches) RevalidateSelection(ctx context.Context, keepPaths []string) error {
	_, err := m.revalidateReview(ctx, keepPaths, nil)
	return err
}

func (m *FolderMatches) revalidateReview(ctx context.Context, keepPaths []string, explicit []ReviewMatch) ([]ReviewGroup, error) {
	if m == nil || m.result.Verification != OwnedFolderVerification {
		return nil, errors.New("folder search is no longer available; search again")
	}
	if err := m.location.Revalidate(ctx); err != nil {
		return nil, err
	}
	groups, err := ResolveReviewGroups(ctx, m.result.Groups, keepPaths, explicit)
	if err != nil {
		return nil, err
	}
	parents := map[string]bool{}
	for _, group := range groups {
		for _, copy := range group.Group.Copies {
			if err := ctx.Err(); err != nil {
				return nil, err
			}
			parent := filepath.Dir(copy.Path)
			if !parents[parent] {
				proof, ok := m.parents[parent]
				if !ok {
					return nil, errChanged
				}
				if err := proof.Revalidate(ctx); err != nil {
					return nil, err
				}
				parents[parent] = true
			}
			if copy.Stamp == nil || copy.Stamp.Check(copy.Path) != nil {
				return nil, fmt.Errorf("%w: %s", errChanged, copy.Path)
			}
		}
	}
	return groups, nil
}
