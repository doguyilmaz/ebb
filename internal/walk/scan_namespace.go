package walk

import (
	"context"
	"path/filepath"
	"runtime"

	"github.com/doguyilmaz/ebb/internal/tree"
)

// A selected subfolder does not include its ancestors in the saved tree.
// Retain a native sync boundary on the root so its descendants inherit it.
func (s *Session) recordScanNamespace() error {
	if runtime.GOOS != "darwin" || s.selection != nil {
		return nil
	}
	preventMaterialization()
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
