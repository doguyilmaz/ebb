package walk

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func BenchmarkCleanupDirectory(b *testing.B) {
	for _, layout := range []struct {
		name               string
		folders, perFolder int
	}{
		{name: "file-heavy", folders: 20, perFolder: 1000},
		{name: "folder-heavy", folders: 2000, perFolder: 10},
	} {
		b.Run(layout.name, func(b *testing.B) {
			root, err := filepath.EvalSymlinks(b.TempDir())
			if err != nil {
				b.Fatal(err)
			}
			for index := range layout.folders {
				sub := filepath.Join(root, fmt.Sprintf("project-%04d", index))
				if err := os.Mkdir(sub, 0700); err != nil {
					b.Fatal(err)
				}
				for file := range layout.perFolder {
					path := filepath.Join(sub, fmt.Sprintf("generated-preview-%04d.bin", file))
					if err := os.WriteFile(path, nil, 0600); err != nil {
						b.Fatal(err)
					}
				}
			}
			stamp, err := inspectionLocationStat(root)
			if err != nil {
				b.Fatal(err)
			}
			b.ReportAllocs()
			for b.Loop() {
				if err := CheckCleanupDirectory(b.Context(), root, stamp.device, stamp.inode); err != nil {
					b.Fatal(err)
				}
			}
		})
	}
}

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
			err := checkCleanupDirectory(ctx, root, stamp.device, stamp.inode, nil, func(ctx context.Context, file *os.File, buffers *scratch, clones bool, next directoryMetadataVisitor) error {
				visits = append(visits, file.Name())
				return visitDirectoryMetadata(ctx, file, buffers, clones, func(name []byte, entry DirectoryEntry) error {
					if filepath.Join(file.Name(), string(name)) == protected {
						entry.syncRoot = marker == "sync root"
						entry.OnlineOnly = marker == "online-only"
						entry.mount = marker == "mount"
					}
					return next(name, entry)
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
	err = checkCleanupDirectory(context.Background(), root, stamp.device, stamp.inode, nil, func(context.Context, *os.File, *scratch, bool, directoryMetadataVisitor) error {
		if err := os.Rename(root, filepath.Join(parent, "original")); err != nil {
			t.Fatal(err)
		}
		return os.Mkdir(root, 0700)
	})
	if !errors.Is(err, syscall.ESTALE) {
		t.Fatalf("a replaced folder was accepted: %v", err)
	}
}

func TestCleanupDirectoryChecksNamesAndOnlineOnlyFilesWithoutOpeningThem(t *testing.T) {
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	stamp, err := inspectionLocationStat(root)
	if err != nil {
		t.Fatal(err)
	}
	for _, entry := range []struct {
		name     string
		dataless bool
		want     error
	}{
		{name: "", want: os.ErrInvalid},
		{name: "..", want: os.ErrInvalid},
		{name: "nested/file", want: os.ErrInvalid},
		{name: "invalid\x00name", want: os.ErrInvalid},
		{name: "invalid\xff", want: os.ErrInvalid},
		{name: "Préférences 東京.bin", dataless: true, want: ErrCleanupDirectorySynced},
	} {
		err := checkCleanupDirectory(t.Context(), root, stamp.device, stamp.inode, nil, func(_ context.Context, _ *os.File, _ *scratch, _ bool, visit directoryMetadataVisitor) error {
			return visit([]byte(entry.name), DirectoryEntry{Kind: tree.KindFile, OnlineOnly: entry.dataless})
		})
		if !errors.Is(err, entry.want) {
			t.Fatalf("metadata for %q: expected %v, got %v", entry.name, entry.want, err)
		}
		if entry.dataless && !strings.Contains(err.Error(), entry.name) {
			t.Fatalf("online-only file path was lost: %v", err)
		}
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
	err = checkCleanupDirectory(t.Context(), root, stamp.device, stamp.inode, nil, func(context.Context, *os.File, *scratch, bool, directoryMetadataVisitor) error {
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
