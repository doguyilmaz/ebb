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
	root    walk.InspectionLocation
	parents map[string]walk.InspectionLocation
	targets []FolderRemoval
	index   map[string]int
	owner   func() error
}

// Selection derives every extra from exact keeper choices. It keeps only the
// selected pairs/proofs, never the full inventory or unrelated match groups.
func (m *FolderMatches) Selection(ctx context.Context, resultTime time.Time, keepPaths []string) (*FolderSelection, error) {
	if m == nil || !m.result.Time.Equal(resultTime) {
		return nil, errors.New("folder result changed; search again before reviewing removal")
	}
	if err := m.RevalidateSelection(ctx, keepPaths); err != nil {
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
	keeps := make(map[string]bool, len(keepPaths))
	for _, path := range keepPaths {
		keeps[path] = true
	}
	proof := &FolderSelection{root: root, parents: map[string]walk.InspectionLocation{}, index: map[string]int{}}
	for _, group := range m.result.Groups {
		var keep *Copy
		for n := range group.Copies {
			if keeps[group.Copies[n].Path] {
				keep = &group.Copies[n]
				break
			}
		}
		if keep == nil {
			continue
		}
		for _, copy := range group.Copies {
			parent := filepath.Dir(copy.Path)
			proof.parents[parent] = m.parents[parent]
			if copy.Path != keep.Path {
				proof.index[copy.Path] = len(proof.targets)
				proof.targets = append(proof.targets, FolderRemoval{Path: copy.Path, Keep: keep.Path, Bytes: copy.Bytes, Stamp: *copy.Stamp, Kept: *keep.Stamp})
			}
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

// RootPath is a guard scope, not target authority. CheckTarget still admits
// only the derived extras and independently verifies their selected keepers.
func (p *FolderSelection) RootPath() string { return p.root.Path() }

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
	if err := p.root.Revalidate(ctx); err != nil {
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
	for _, target := range p.targets {
		if err := p.CheckTarget(ctx, target.Path); err != nil {
			return err
		}
	}
	return nil
}

func (p *FolderSelection) RetainedBytes() uint64 {
	if p == nil {
		return 0
	}
	bytes := p.root.RetainedBytes() + uint64(cap(p.targets))*192 + 256
	for _, target := range p.targets {
		bytes += uint64(len(target.Path)+len(target.Keep)) + 64
	}
	for parent, proof := range p.parents {
		bytes += uint64(len(parent)) + proof.RetainedBytes() + 128
	}
	return bytes
}
