package dupes

import (
	"context"
	"errors"
	"path/filepath"
	"slices"
	"time"

	"github.com/doguyilmaz/ebb/internal/walk"
)

// FolderRemoval is copied display/planning data. Only a live FolderSelection
// carries the private namespace evidence needed to use it.
type FolderRemoval struct {
	Path, Keep string
	Bytes      uint64
	Stamp      FileStamp
	Kept       FileStamp
}

type FolderSelection struct {
	root     walk.InspectionLocation
	parents  map[string]walk.InspectionLocation
	targets  []FolderRemoval
	retained []string
	index    map[string]int
	owner    func() error
}

// Selection derives every extra from exact keeper choices. It keeps only the
// selected pairs/proofs, never the full inventory or unrelated match groups.
func (m *FolderMatches) Selection(ctx context.Context, resultTime time.Time, keepPaths []string, explicit []ReviewMatch) (*FolderSelection, error) {
	if m == nil || !m.result.Time.Equal(resultTime) {
		return nil, errors.New("folder result changed; search again before reviewing removal")
	}
	matches, err := m.revalidateReview(ctx, keepPaths, explicit)
	if err != nil {
		return nil, err
	}
	// Removing a selected child changes directory timestamps. Retain namespace
	// identity/flags for per-item checks, not sibling-driven root timestamps.
	root, err := walk.ReadInspectionParent(ctx, m.location.Path())
	if err != nil {
		return nil, err
	}
	if !root.SameObject(m.location) || root.ResolvedPath() != m.location.ResolvedPath() {
		return nil, errChanged
	}
	proof := &FolderSelection{root: root, parents: map[string]walk.InspectionLocation{}, index: map[string]int{}}
	for _, match := range matches {
		group := match.Group
		var keep *Copy
		for n := range group.Copies {
			if group.Copies[n].Path == match.Keep {
				keep = &group.Copies[n]
				break
			}
		}
		proof.retained = append(proof.retained, keep.Path)
		keepParent := filepath.Dir(keep.Path)
		proof.parents[keepParent] = m.parents[keepParent]
		for _, copy := range group.Copies {
			if !match.Includes(copy.Path) {
				if copy.Path != keep.Path {
					proof.retained = append(proof.retained, copy.Path)
				}
				continue
			}
			parent := filepath.Dir(copy.Path)
			proof.parents[parent] = m.parents[parent]
			proof.index[copy.Path] = len(proof.targets)
			proof.targets = append(proof.targets, FolderRemoval{Path: copy.Path, Keep: keep.Path, Bytes: copy.Bytes, Stamp: *copy.Stamp, Kept: *keep.Stamp})
		}
	}
	return proof, nil
}

// BindOwner narrows a fresh proof once to a facade-owned live result. The
// callback must enforce expiry/cancellation; it cannot be reconstructed by JSON.
func (p *FolderSelection) BindOwner(validate func() error) (*FolderSelection, error) {
	if p == nil || len(p.targets) == 0 || p.owner != nil || validate == nil {
		return nil, errors.New("folder selection needs its original live owner")
	}
	if err := validate(); err != nil {
		return nil, err
	}
	bound := *p
	bound.owner = validate
	return &bound, nil
}

func (p *FolderSelection) CheckOwner(ctx context.Context) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	if p == nil || p.owner == nil || len(p.targets) == 0 {
		return errors.New("folder selection is no longer available; review it again")
	}
	return p.owner()
}

func (p *FolderSelection) Targets() []FolderRemoval { return slices.Clone(p.targets) }
func (p *FolderSelection) RetainedPaths() []string  { return slices.Clone(p.retained) }

// RootPath is a guard scope, not target authority. CheckTarget still admits
// only the derived extras and independently verifies their selected keepers.
func (p *FolderSelection) RootPath() string { return p.root.Path() }

// RevalidateLocation checks the folder identity without reopening its files.
func (p *FolderSelection) RevalidateLocation(ctx context.Context) error {
	return p.root.Revalidate(ctx)
}

// CheckTarget is repeated immediately before each action. Previously removed
// extras need not exist, but this target and its keeper must both be unchanged.
func (p *FolderSelection) CheckTarget(ctx context.Context, path string) error {
	if err := p.CheckOwner(ctx); err != nil {
		return err
	}
	n, ok := p.index[path]
	if !ok {
		return errors.New("file is not an extra in this folder selection")
	}
	if err := p.RevalidateLocation(ctx); err != nil {
		return err
	}
	target := p.targets[n]
	for _, file := range []string{target.Path, target.Keep} {
		proof, ok := p.parents[filepath.Dir(file)]
		if !ok {
			return errChanged
		}
		if err := proof.Revalidate(ctx); err != nil {
			return err
		}
	}
	if err := target.Kept.Check(target.Keep); err != nil {
		return err
	}
	if err := target.Stamp.Check(target.Path); err != nil {
		return err
	}
	return p.CheckOwner(ctx)
}

func (p *FolderSelection) Revalidate(ctx context.Context) error {
	if err := p.CheckOwner(ctx); err != nil {
		return err
	}
	// A review reads the complete selection without moving files. Verify its
	// directory identities on both sides of that read. Execution still uses
	// CheckTarget immediately before each individual move.
	checkLocations := func() error {
		if err := p.RevalidateLocation(ctx); err != nil {
			return err
		}
		for _, parent := range p.parents {
			if err := parent.Revalidate(ctx); err != nil {
				return err
			}
		}
		return nil
	}
	if err := checkLocations(); err != nil {
		return err
	}
	var previousKeeper string
	for _, target := range p.targets {
		if err := p.CheckOwner(ctx); err != nil {
			return err
		}
		if target.Keep != previousKeeper {
			if err := target.Kept.Check(target.Keep); err != nil {
				return err
			}
			previousKeeper = target.Keep
		}
		if err := target.Stamp.Check(target.Path); err != nil {
			return err
		}
	}
	if err := checkLocations(); err != nil {
		return err
	}
	return p.CheckOwner(ctx)
}

func (p *FolderSelection) RetainedBytes() uint64 {
	if p == nil {
		return 0
	}
	bytes := p.root.RetainedBytes() + uint64(cap(p.targets))*192 + 256
	for _, target := range p.targets {
		bytes += uint64(len(target.Path)+len(target.Keep)) + 64
	}
	for _, path := range p.retained {
		bytes += uint64(len(path)) + 16
	}
	for parent, proof := range p.parents {
		bytes += uint64(len(parent)) + proof.RetainedBytes() + 128
	}
	return bytes
}
