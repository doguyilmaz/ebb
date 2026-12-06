//go:build darwin

package dupes

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestIndependentFolderInventoryKeepsItsTreePrivateAndSkipsAppData(t *testing.T) {
	root := t.TempDir()
	for _, dir := range []string{"Documents", "Library/Caches", "Tool.app/Contents", ".hidden", "node_modules/pkg"} {
		write(t, filepath.Join(root, dir, "copy.bin"), content(3, 1<<20))
	}
	inventory, err := InspectFolder(context.Background(), root, nil)
	if err != nil {
		t.Fatal(err)
	}
	summary := inventory.Summary()
	if summary.Root != root || summary.Files != 1 || summary.Directories != 2 || summary.Problems != 0 {
		t.Fatalf("inventory summary: %+v", summary)
	}
	if inventory.tree.Node(inventory.tree.Root()).Flags&tree.FlagInspection == 0 {
		t.Fatal("targeted inventory lost private ownership")
	}
	var snapshot bytes.Buffer
	if inventory.tree.Save(&snapshot) == nil || snapshot.Len() != 0 {
		t.Fatal("targeted inventory can replace the full disk scan")
	}
	if err := inventory.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	// Replacing the selected directory invalidates the inventory even when
	// the same spelling now names another valid folder.
	if err := os.Rename(root, root+"-retired"); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(root + "-retired") })
	if err := os.Mkdir(root, 0700); err != nil {
		t.Fatal(err)
	}
	if inventory.Revalidate(context.Background()) == nil {
		t.Fatal("replacement root reused the earlier inventory")
	}
}

func TestIndependentFolderInventoryRejectsCancelledExcludedAndLinkedRoots(t *testing.T) {
	root := t.TempDir()
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if inventory, err := InspectFolder(ctx, root, nil); inventory != nil || !errors.Is(err, context.Canceled) {
		t.Fatalf("cancelled inventory: %v", err)
	}
	excluded := filepath.Join(root, "Library", "Caches")
	if err := os.MkdirAll(excluded, 0700); err != nil {
		t.Fatal(err)
	}
	if inventory, err := InspectFolder(context.Background(), excluded, nil); inventory != nil || !errors.Is(err, ErrExcludedScope) {
		t.Fatalf("excluded folder: %v", err)
	}
	alias := filepath.Join(t.TempDir(), "alias")
	if err := os.Symlink(root, alias); err != nil {
		t.Fatal(err)
	}
	if inventory, err := InspectFolder(context.Background(), alias, nil); inventory != nil || err == nil {
		t.Fatal("leaf link admitted as owned folder")
	}
	file := filepath.Join(root, "document.pdf")
	write(t, file, content(2, 1<<20))
	if inventory, err := InspectFolder(context.Background(), file, nil); inventory != nil || !errors.Is(err, ErrInvalidScope) {
		t.Fatalf("file admitted as folder: %v", err)
	}
}
