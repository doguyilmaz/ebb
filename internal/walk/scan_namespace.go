package walk

import (
	"context"
	"path/filepath"
	"runtime"

	"github.com/doguyilmaz/ebb/internal/tree"
)

// ObserveScanSyncScope checks the source of a saved scan for positive native
// sync evidence. It only reads metadata and leaves other provider detection
// to the separate cloud-location guards.
func ObserveScanSyncScope(ctx context.Context, path string) bool {
	if runtime.GOOS != "darwin" || ctx.Err() != nil || !validStoragePath(path) {
		return false
	}
	if preventMaterialization() != nil {
		return false
	}
	if hasSyncAncestor(ctx, path, inspectionLocationStat) {
		return true
	}
	resolved, err := filepath.EvalSymlinks(path)
	return err == nil && resolved != path && hasSyncAncestor(ctx, resolved, inspectionLocationStat)
}

// A selected subfolder does not include its ancestors in the saved tree.
// Retain a native sync boundary on the root so its descendants inherit it.
func (s *Session) recordScanNamespace() error {
	if runtime.GOOS != "darwin" || s.selection != nil {
		return nil
	}
	return s.recordSyncAncestors(inspectionLocationStat)
}

func (s *Session) recordSyncAncestors(observe func(string) (inspectionLocationStamp, error)) error {
	id := s.t.Root()
	if s.t.Node(id).Flags&tree.FlagSyncRoot == 0 {
		if !hasSyncAncestor(s.requestContext, s.ioRoot, observe) &&
			(s.root == s.ioRoot || !hasSyncAncestor(s.requestContext, s.root, observe)) {
			return nil
		}
		// A refresh with no changed directories can share the published tree.
		// Require a new full scan before publishing a newly observed boundary.
		if s.update {
			return ErrBoundUpdateNeedsFull
		}
		s.t.Write(func(w *tree.Writer) { w.SetFlags(id, tree.FlagSyncRoot) })
	}
	s.storageBoundary = true
	return nil
}

func hasSyncAncestor(ctx context.Context, path string, observe func(string) (inspectionLocationStamp, error)) bool {
	for hops := 0; hops < 256 && ctx.Err() == nil; hops++ {
		stamp, err := observe(path)
		if err == nil && stamp.extended&efIsSyncRoot != 0 {
			return true
		}
		// A mount is an independent namespace. For an unavailable path or
		// an alias, a real parent can still supply positive sync evidence.
		parent := filepath.Dir(path)
		if (err == nil && stamp.mount) || parent == path {
			return false
		}
		path = parent
	}
	return false
}
