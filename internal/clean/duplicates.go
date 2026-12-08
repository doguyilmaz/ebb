package clean

import (
	"context"
	"errors"
	"fmt"
	"path/filepath"
	"time"

	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
)

// DuplicateSelection names the search shown to the person and the copy to
// keep in each selected group. The engine derives all removal paths itself.
type DuplicateSelection struct {
	ResultTime time.Time            `json:"resultTime"`
	KeepPaths  []string             `json:"keepPaths"`
	CopyGroups *[]dupes.ReviewMatch `json:"copyGroups,omitempty"`
}

func (s DuplicateSelection) ExplicitCopyGroups() []dupes.ReviewMatch {
	if s.CopyGroups == nil {
		return nil
	}
	if groups := *s.CopyGroups; groups != nil {
		return groups
	}
	return []dupes.ReviewMatch{}
}

type duplicateProof struct {
	keepPath string
	keep     dupes.FileStamp
	target   dupes.FileStamp
}

var ErrDuplicateResultChanged = errors.New("duplicate results are no longer current; search again before reviewing removal")

// CheckDuplicateFiles checks the files in a saved-scan review before approval.
// Folder reviews also own directory evidence and use FolderSelection.Revalidate.
func (p *Plan) CheckDuplicateFiles(ctx context.Context, links volume.Firmlinks) error {
	checked := make(map[string]dupes.FileStamp)
	for _, item := range p.Items {
		if err := ctx.Err(); err != nil {
			return err
		}
		proof := item.duplicate
		if proof == nil {
			return ErrDuplicateResultChanged
		}
		if previous, ok := checked[proof.keepPath]; !ok || previous != proof.keep {
			if err := proof.keep.Check(links.Real(proof.keepPath)); err != nil {
				return fmt.Errorf("%w: the copy to keep changed or is unavailable: %s", ErrDuplicateResultChanged, proof.keepPath)
			}
			checked[proof.keepPath] = proof.keep
		}
		if err := proof.target.Check(links.Real(item.Path)); err != nil {
			return fmt.Errorf("%w: the selected copy changed or is unavailable: %s", ErrDuplicateResultChanged, item.Path)
		}
	}
	return nil
}

func (p *Planner) duplicateItems(ctx context.Context, selection DuplicateSelection) ([]Item, []string, error) {
	result := p.DuplicateResult
	if result == nil || !selection.ResultTime.Equal(result.Time) || result.Verification != dupes.StableFilesVerification {
		return nil, nil, ErrDuplicateResultChanged
	}
	if selection.CopyGroups == nil && len(selection.KeepPaths) == 0 {
		return nil, nil, ErrEmptyPlan
	}
	selected, err := dupes.ResolveReviewGroups(ctx, result.Groups, selection.KeepPaths, selection.ExplicitCopyGroups())
	if err != nil {
		return nil, nil, err
	}
	var items []Item
	var retained []string
	for _, match := range selected {
		group, keepPath := match.Group, match.Keep
		if len(group.Hash) != 64 {
			return nil, nil, ErrDuplicateResultChanged
		}
		var kept *dupes.FileStamp
		for _, copy := range group.Copies {
			if err := ctx.Err(); err != nil {
				return nil, nil, err
			}
			if !filepath.IsAbs(copy.Path) || filepath.Clean(copy.Path) != copy.Path || copy.Stamp == nil || !copy.Stamp.Verifiable() {
				return nil, nil, ErrDuplicateResultChanged
			}
			real := p.Links.Real(copy.Path)
			// Results persisted by older versions may have been searched from
			// inside an excluded directory. Fresh stamps do not make app-owned
			// files appropriate duplicate-removal candidates.
			if err := dupes.CheckSearchFolder(filepath.Dir(real)); err != nil {
				return nil, nil, fmt.Errorf("%w: %w", ErrDuplicateResultChanged, err)
			}
			if p.Tree == nil {
				return nil, nil, ErrDuplicateResultChanged
			}
			id, ok := p.Tree.Lookup(real)
			if !ok || p.Tree.Node(id).Kind != tree.KindFile {
				return nil, nil, ErrDuplicateResultChanged
			}
			if err := copy.Stamp.Check(real); err != nil {
				return nil, nil, fmt.Errorf("%w: %s changed or is no longer available", ErrDuplicateResultChanged, copy.Path)
			}
			if copy.Path == keepPath {
				kept = copy.Stamp
			}
		}
		retained = append(retained, keepPath)
		for _, copy := range group.Copies {
			if !match.Includes(copy.Path) {
				if copy.Path != keepPath {
					retained = append(retained, copy.Path)
				}
				continue
			}
			items = append(items, Item{Path: copy.Path, Title: filepath.Base(copy.Path), Bytes: copy.Bytes,
				Safety: finding.Caution, Action: finding.Action{Kind: "trash"},
				duplicate: &duplicateProof{keepPath: keepPath, keep: *kept, target: *copy.Stamp}})
		}
	}
	return items, retained, nil
}
