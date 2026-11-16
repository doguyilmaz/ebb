package clean

import (
	"errors"
	"fmt"
	"path/filepath"
	"time"

	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/tree"
)

// DuplicateSelection names the search shown to the person and the copy to
// keep in each selected group. The engine derives all removal paths itself.
type DuplicateSelection struct {
	ResultTime time.Time `json:"resultTime"`
	KeepPaths  []string  `json:"keepPaths"`
}

type duplicateProof struct {
	keepPath string
	keep     dupes.FileStamp
	target   dupes.FileStamp
}

var ErrDuplicateResultChanged = errors.New("duplicate results are no longer current; search again before reviewing removal")

func (p *Planner) duplicateItems(selection DuplicateSelection) ([]Item, error) {
	result := p.DuplicateResult
	if result == nil || !selection.ResultTime.Equal(result.Time) || result.Verification != dupes.StableFilesVerification {
		return nil, ErrDuplicateResultChanged
	}
	if len(selection.KeepPaths) == 0 {
		return nil, ErrEmptyPlan
	}
	byPath := make(map[string]int)
	for index, group := range result.Groups {
		for _, copy := range group.Copies {
			if _, exists := byPath[copy.Path]; exists {
				return nil, ErrDuplicateResultChanged
			}
			byPath[copy.Path] = index
		}
	}
	keeps, selectedGroups := map[string]bool{}, map[int]bool{}
	for _, keep := range selection.KeepPaths {
		index, ok := byPath[keep]
		if !ok || selectedGroups[index] {
			return nil, errors.New("choose exactly one copy to keep in each selected duplicate group")
		}
		selectedGroups[index], keeps[keep] = true, true
	}
	var items []Item
	for _, keepPath := range selection.KeepPaths {
		group := result.Groups[byPath[keepPath]]
		if len(group.Copies) < 2 || len(group.Hash) != 64 {
			return nil, ErrDuplicateResultChanged
		}
		var kept *dupes.FileStamp
		for _, copy := range group.Copies {
			if !filepath.IsAbs(copy.Path) || filepath.Clean(copy.Path) != copy.Path || copy.Stamp == nil || !copy.Stamp.Verifiable() {
				return nil, ErrDuplicateResultChanged
			}
			real := p.Links.Real(copy.Path)
			// Results persisted by older versions may have been searched from
			// inside an excluded directory. Fresh stamps do not make app-owned
			// files appropriate duplicate-removal candidates.
			if err := dupes.CheckSearchFolder(filepath.Dir(real)); err != nil {
				return nil, fmt.Errorf("%w: %w", ErrDuplicateResultChanged, err)
			}
			if p.Tree == nil {
				return nil, ErrDuplicateResultChanged
			}
			id, ok := p.Tree.Lookup(real)
			if !ok || p.Tree.Node(id).Kind != tree.KindFile {
				return nil, ErrDuplicateResultChanged
			}
			if err := copy.Stamp.Check(real); err != nil {
				return nil, fmt.Errorf("%w: %s changed or is no longer available", ErrDuplicateResultChanged, copy.Path)
			}
			if copy.Path == keepPath {
				kept = copy.Stamp
			}
		}
		if kept == nil {
			return nil, ErrDuplicateResultChanged
		}
		for _, copy := range group.Copies {
			if copy.Path == keepPath {
				continue
			}
			if keeps[copy.Path] {
				return nil, errors.New("a copy selected to stay cannot also be removed")
			}
			items = append(items, Item{Path: copy.Path, Title: filepath.Base(copy.Path), Bytes: copy.Bytes,
				Safety: finding.Caution, Action: finding.Action{Kind: "trash"},
				duplicate: &duplicateProof{keepPath: keepPath, keep: *kept, target: *copy.Stamp}})
		}
	}
	return items, nil
}
