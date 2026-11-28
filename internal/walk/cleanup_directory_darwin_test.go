package walk

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"testing"
)

func TestCleanupDirectoryReadsOnlyLocalMetadata(t *testing.T) {
	root := t.TempDir()
	protected := filepath.Join(root, "Projects", "Studio Archive")
	if err := os.MkdirAll(filepath.Join(protected, "Reference"), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(t.TempDir(), filepath.Join(root, "External shortcut")); err != nil {
		t.Fatal(err)
	}
	physical, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	stamp, err := inspectionLocationStat(physical)
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	if err := CheckCleanupDirectory(ctx, root, stamp.device, stamp.inode); err != nil {
		t.Fatalf("an ordinary local folder was refused: %v", err)
	}
	for _, marker := range []string{"sync root", "online-only", "mount"} {
		t.Run(marker, func(t *testing.T) {
			var visits []string
			err := checkCleanupDirectory(ctx, root, stamp.device, stamp.inode, func(ctx context.Context, file *os.File, buffers *scratch, clones bool, next func(DirectoryEntry) error) error {
				visits = append(visits, file.Name())
				return visitDirectoryEntries(ctx, file, buffers, clones, func(entry DirectoryEntry) error {
					if filepath.Join(file.Name(), entry.Name) == protected {
						entry.syncRoot = marker == "sync root"
						entry.dataless = marker == "online-only"
						entry.mount = marker == "mount"
					}
					return next(entry)
				})
			})
			if marker == "mount" {
				if !errors.Is(err, syscall.EXDEV) {
					t.Fatalf("mount boundary was accepted: %v", err)
				}
			} else if !errors.Is(err, ErrCleanupDirectorySynced) || !strings.Contains(err.Error(), protected) {
				t.Fatalf("the protected descendant was not reported: %v", err)
			}
			if len(visits) != 2 || visits[0] != root || visits[1] != filepath.Dir(protected) {
				t.Fatalf("opened directories beyond the permitted subtree: %v", visits)
			}
		})
	}
}

func TestCleanupDirectoryRejectsReplacedReviewedFolder(t *testing.T) {
	parent, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	root := filepath.Join(parent, "reviewed")
	if err := os.Mkdir(root, 0700); err != nil {
		t.Fatal(err)
	}
	stamp, err := inspectionLocationStat(root)
	if err != nil {
		t.Fatal(err)
	}
	err = checkCleanupDirectory(context.Background(), root, stamp.device, stamp.inode, func(context.Context, *os.File, *scratch, bool, func(DirectoryEntry) error) error {
		if err := os.Rename(root, filepath.Join(parent, "original")); err != nil {
			t.Fatal(err)
		}
		return os.Mkdir(root, 0700)
	})
	if !errors.Is(err, syscall.ESTALE) {
		t.Fatalf("a replaced folder was accepted: %v", err)
	}
}

func TestCleanupDirectoryAcceptsMacOSPathSpellings(t *testing.T) {
	fixture, err := os.MkdirTemp("/private/tmp", "ebb-review-alias-")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(fixture) })
	local := filepath.Join(fixture, "Checked folder")
	if err := os.MkdirAll(filepath.Join(local, "Child"), 0700); err != nil {
		t.Fatal(err)
	}
	stamp, err := inspectionLocationStat(local)
	if err != nil {
		t.Fatal(err)
	}
	short := filepath.Join("/tmp", filepath.Base(fixture), "Checked folder")
	for _, path := range []string{local, short} {
		if err := CheckCleanupDirectory(t.Context(), path, stamp.device, stamp.inode); err != nil {
			t.Errorf("the same local folder was refused through %q: %v", path, err)
		}
	}
}

func TestCleanupDirectoryKeepsAliasesBoundToTheReviewedFolder(t *testing.T) {
	parent, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	first := filepath.Join(parent, "original")
	other := filepath.Join(parent, "other")
	for _, folder := range []string{first, other} {
		if err := os.MkdirAll(filepath.Join(folder, "Checked folder"), 0700); err != nil {
			t.Fatal(err)
		}
	}
	alias := filepath.Join(parent, "alias")
	if err := os.Symlink(first, alias); err != nil {
		t.Fatal(err)
	}
	stamp, err := inspectionLocationStat(filepath.Join(first, "Checked folder"))
	if err != nil {
		t.Fatal(err)
	}
	root := filepath.Join(alias, "Checked folder")
	if err := CheckCleanupDirectory(t.Context(), root, stamp.device, stamp.inode); err != nil {
		t.Errorf("unchanged parent alias was refused: %v", err)
	}
	err = checkCleanupDirectory(t.Context(), root, stamp.device, stamp.inode, func(context.Context, *os.File, *scratch, bool, func(DirectoryEntry) error) error {
		if err := os.Remove(alias); err != nil {
			return err
		}
		return os.Symlink(other, alias)
	})
	if !errors.Is(err, syscall.ESTALE) {
		t.Fatalf("a changed parent location wasn't reported as stale: %v", err)
	}
	leaf := filepath.Join(parent, "Linked folder")
	if err := os.Symlink(filepath.Join(first, "Checked folder"), leaf); err != nil {
		t.Fatal(err)
	}
	if err := CheckCleanupDirectory(t.Context(), leaf, stamp.device, stamp.inode); err == nil {
		t.Fatal("a linked leaf was accepted as a reviewed folder")
	}
}
