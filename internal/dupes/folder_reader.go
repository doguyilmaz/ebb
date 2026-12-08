package dupes

import (
	"context"
	"errors"
	"path/filepath"
	"sync"

	"github.com/doguyilmaz/ebb/internal/walk"
)

var ErrFolderProofLimit = errors.New("this search needs too much location evidence; choose a smaller folder")

const folderProofBytes = 64 << 20

// A search owns immutable parent proofs shared by files in the same directory.
// No native I/O occurs while mu is held. FileStamp separately binds the actual
// regular-file content, while parent proofs bind aliases, native flags/device
// and every ancestor before/after each content read.
type folderReader struct {
	root    walk.InspectionLocation
	cancel  context.CancelCauseFunc
	mu      sync.Mutex
	parents map[string]walk.InspectionLocation
	bytes   uint64
}

func (r *folderReader) parent(ctx context.Context, path string) (walk.InspectionLocation, error) {
	directory := filepath.Dir(path)
	r.mu.Lock()
	proof, exists := r.parents[directory]
	r.mu.Unlock()
	if exists {
		return proof, nil
	}
	proof, err := proveFolderParent(ctx, r.root, directory)
	if err != nil {
		return walk.InspectionLocation{}, err
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	if existing, ok := r.parents[directory]; ok {
		return existing, nil
	}
	charge := proof.RetainedBytes() + uint64(len(directory)) + 128
	if charge > folderProofBytes-r.bytes {
		r.cancel(ErrFolderProofLimit)
		return walk.InspectionLocation{}, ErrFolderProofLimit
	}
	r.parents[directory] = proof
	r.bytes += charge
	return proof, nil
}

func proveFolderParent(ctx context.Context, root walk.InspectionLocation, directory string) (walk.InspectionLocation, error) {
	relative, err := filepath.Rel(root.Path(), directory)
	if err != nil || !filepath.IsLocal(relative) {
		return walk.InspectionLocation{}, errChanged
	}
	if err := CheckSearchFolder(directory); err != nil {
		return walk.InspectionLocation{}, err
	}
	proof, err := walk.ReadInspectionParent(ctx, directory)
	if err != nil {
		return walk.InspectionLocation{}, err
	}
	if proof.ResolvedPath() != filepath.Join(root.ResolvedPath(), relative) ||
		proof.Device() != root.Device() || !root.Contains(proof) {
		return walk.InspectionLocation{}, errChanged
	}
	if err := CheckSearchFolder(proof.ResolvedPath()); err != nil {
		return walk.InspectionLocation{}, err
	}
	return proof, nil
}

func (r *folderReader) read(ctx context.Context, c *cand, sampled bool, buffer *digestBuffer) (string, error) {
	proof, err := r.parent(ctx, c.path)
	if err != nil {
		return "", err
	}
	if err := proof.Revalidate(ctx); err != nil {
		return "", err
	}
	hash, err := digestCandidate(ctx, c, sampled, buffer)
	if err != nil {
		return "", err
	}
	if err := proof.Revalidate(ctx); err != nil {
		return "", err
	}
	// A new hardlink made after enumeration must not become newly reclaimable
	// data simply because the inventory had not seen its other name.
	if c.stamp == nil || c.stamp.Links != 1 {
		return "", errChanged
	}
	return hash, nil
}
