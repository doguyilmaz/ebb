package dupes

import (
	"context"
	"os"
	"path/filepath"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// FindBound searches files recorded beneath a saved, identity-bound scan.
// A reference of tree.None searches all eligible files in the chosen scope.
func FindBound(ctx context.Context, t *tree.Tree, links volume.Firmlinks, root tree.ID, minSize uint64, reference tree.ID, identity string, progress func(Progress)) (Result, error) {
	if err := ValidateScope(t, root); err != nil {
		return Result{}, err
	}
	scanRoot := t.RootPath()
	var result Result
	err := walk.WithBoundFileReads(ctx, scanRoot, identity, func(open func(string) (*os.File, error)) error {
		openCandidate := func(path string) (*os.File, error) {
			relative, err := filepath.Rel(scanRoot, path)
			if err != nil {
				return nil, err
			}
			return open(relative)
		}
		var err error
		result, err = findWithReader(ctx, t, links, root, minSize, reference, progress, func(ctx context.Context, candidate *cand, sampled bool, buffer *digestBuffer) (string, error) {
			return digestCandidateWithOpener(ctx, candidate, sampled, buffer, openCandidate)
		})
		return err
	})
	return result, err
}
