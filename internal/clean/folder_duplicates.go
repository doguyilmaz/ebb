package clean

import (
	"context"
	"path/filepath"
	"slices"

	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/finding"
)

// PlanFolderDuplicates accepts native proof, not client-supplied targets or a
// serialized result. Generic planning guards and mandatory approval still apply.
func (p *Planner) PlanFolderDuplicates(ctx context.Context, proof *dupes.FolderSelection, source string) (*Plan, error) {
	if err := proof.Revalidate(ctx); err != nil {
		return nil, err
	}
	var items []Item
	for _, target := range proof.Targets() {
		items = append(items, Item{Path: target.Path, Title: filepath.Base(target.Path), Bytes: target.Bytes,
			Safety: finding.Caution, Action: finding.Action{Kind: "trash"}, folderDuplicate: proof,
			duplicate: &duplicateProof{keepPath: target.Keep, keep: target.Kept, target: target.Stamp}})
	}
	plan, err := p.planItems(ctx, items, source)
	if err == nil {
		plan.NeedsApproval = true
		plan.DuplicateKeepPaths = proof.RetainedPaths()
		plan.FolderLocation = proof.RootPath()
	}
	return plan, err
}

// ReleaseFolderProof drops heavy private ownership without mutating a copy
// already handed to a reader. Retired reviews cannot fall back to generic work.
func (p *Plan) ReleaseFolderProof() {
	p.Items = slices.Clone(p.Items)
	for n := range p.Items {
		p.Items[n].folderDuplicate = nil
	}
}
