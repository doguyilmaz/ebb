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
	stamp, err := inspectionLocationStat(root)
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
	parent := t.TempDir()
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
