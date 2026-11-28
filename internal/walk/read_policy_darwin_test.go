package walk

import (
	"context"
	"errors"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestLocalReadersStopBeforeOpeningStorageWhenPolicyFails(t *testing.T) {
	unavailable := errors.New("test could not establish local-only reads")
	original := preventMaterialization
	preventMaterialization = func() error { return unavailable }
	t.Cleanup(func() { preventMaterialization = original })

	ctx := context.Background()
	// This path has no backing directory. Looking at the path first would
	// produce a missing-file error instead of the policy refusal.
	root := filepath.Join(t.TempDir(), "unavailable folder")
	for _, reader := range []string{"", "generic"} {
		if session, err := Start(ctx, Options{Root: root, Reader: reader}); session != nil || !errors.Is(err, unavailable) {
			t.Fatalf("scan (%q) continued past a refused policy: %v", reader, err)
		}
		if result, err := Update(ctx, tree.New(root), []string{root}, nil, Options{Reader: reader}); result != nil || !errors.Is(err, unavailable) {
			t.Fatalf("refresh (%q) continued past a refused policy: %v", reader, err)
		}
	}
	if err := VisitDirectory(ctx, root, ".", func(DirectoryEntry) error {
		t.Error("directory visitor ran without the local-only policy")
		return nil
	}); !errors.Is(err, unavailable) {
		t.Fatalf("live directory read: %v", err)
	}
	if _, err := ReadInspectionLocation(ctx, root); !errors.Is(err, unavailable) {
		t.Fatalf("inspection location read: %v", err)
	}
	if _, err := ObserveStorageFolder(ctx, root); !errors.Is(err, unavailable) {
		t.Fatalf("storage location discovery: %v", err)
	}
	if _, err := CaptureScanRootIdentity(ctx, root); !errors.Is(err, unavailable) || errors.Is(err, ErrScanRootAccessDenied) {
		t.Fatalf("metadata capture continued past a refused policy: %v", err)
	}
	if err := VerifyReadableScanRoot(ctx, root, "earlier-identity"); !errors.Is(err, ErrScanRootChanged) || errors.Is(err, ErrScanRootAccessDenied) {
		t.Fatalf("readable capture continued past a refused policy: %v", err)
	}
}
