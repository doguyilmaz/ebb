package dupes

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func referenceTree(t *testing.T, root string) *tree.Tree {
	t.Helper()
	scan, err := walk.Scan(context.Background(), walk.Options{Root: root, SmallThreshold: 1}, time.Hour, nil)
	if err != nil {
		t.Fatal(err)
	}
	return scan.Tree
}

func referenceID(t *testing.T, tr *tree.Tree, path string) tree.ID {
	t.Helper()
	id, ok := tr.Lookup(path)
	if !ok {
		t.Fatalf("fixture not in tree: %s", path)
	}
	return id
}

func TestReferenceFindChecksOnlyItsSizeAndKeepsTheSelectedFileFirst(t *testing.T) {
	root := t.TempDir()
	data := content(1, 2<<20)
	selected := filepath.Join(root, "chosen.pdf")
	write(t, selected, data)
	write(t, filepath.Join(root, "copy.bin"), data)
	edited := bytes.Clone(data)
	edited[len(edited)/2] ^= 0xff
	write(t, filepath.Join(root, "same-ends-different-middle.pdf"), edited)
	for _, name := range []string{"unrelated-a", "unrelated-b"} {
		write(t, filepath.Join(root, name), content(8, len(data)))
	}
	for _, name := range []string{"different-size-a", "different-size-b"} {
		write(t, filepath.Join(root, name), content(4, 3<<20))
	}
	tr := referenceTree(t, root)
	// Missing other-size files must not be opened or counted as unreadable.
	if err := os.Remove(filepath.Join(root, "different-size-a")); err != nil {
		t.Fatal(err)
	}
	result, err := FindReference(context.Background(), tr, volume.Firmlinks{}, tr.Root(), referenceID(t, tr, selected), nil)
	if err != nil {
		t.Fatal(err)
	}
	if result.ReferencePath != selected || len(result.Groups) != 1 || len(result.Groups[0].Copies) != 2 || result.Groups[0].Copies[0].Path != selected {
		t.Fatalf("reference group: %+v", result)
	}
	if result.Hashed != 3 || result.Skipped != 0 || result.Verification != StableFilesVerification {
		t.Fatalf("scope/proof: %+v", result)
	}
	for _, copy := range result.Groups[0].Copies {
		if copy.Stamp == nil || copy.Stamp.Check(copy.Path) != nil {
			t.Fatal("exact reference match lost its file proof")
		}
	}
}

func TestReferenceRejectsMissingReplacedExcludedSmallAndOutsideScopeFiles(t *testing.T) {
	for _, kind := range []string{"missing", "symlink", "excluded", "small", "outside", "folder"} {
		t.Run(kind, func(t *testing.T) {
			root := t.TempDir()
			selected := filepath.Join(root, "selected.bin")
			if kind == "excluded" {
				selected = filepath.Join(root, "Library", "selected.bin")
			}
			size := 2 << 20
			if kind == "small" {
				size = 512
			}
			write(t, selected, content(1, size))
			write(t, filepath.Join(root, "Scope", "copy.bin"), content(1, size))
			tr := referenceTree(t, root)
			ref := referenceID(t, tr, selected)
			scope := tr.Root()
			switch kind {
			case "missing":
				if err := os.Remove(selected); err != nil {
					t.Fatal(err)
				}
			case "symlink":
				if err := os.Remove(selected); err != nil {
					t.Fatal(err)
				}
				if err := os.Symlink(filepath.Join(root, "Scope", "copy.bin"), selected); err != nil {
					t.Fatal(err)
				}
			case "outside":
				scope = referenceID(t, tr, filepath.Join(root, "Scope"))
			case "folder":
				ref = tr.Root()
			}
			if _, err := FindReference(context.Background(), tr, volume.Firmlinks{}, scope, ref, nil); !errors.Is(err, ErrReferenceUnavailable) {
				t.Fatalf("%s reference accepted: %v", kind, err)
			}
		})
	}
}

func TestChangedReferenceCannotBecomeAnUnrelatedGroupOrAnEmptySuccess(t *testing.T) {
	root := t.TempDir()
	selected := filepath.Join(root, "selected.bin")
	data := content(3, 2<<20)
	for _, name := range []string{"selected.bin", "a.bin", "b.bin"} {
		write(t, filepath.Join(root, name), data)
	}
	tr := referenceTree(t, root)
	changed := false
	_, err := FindReference(context.Background(), tr, volume.Firmlinks{}, tr.Root(), referenceID(t, tr, selected), func(p Progress) {
		if p.Phase == "sample" && p.Done == p.Total && !changed {
			changed = true
			if err := os.Rename(selected, selected+".old"); err != nil {
				t.Error(err)
				return
			}
			write(t, selected, data)
		}
	})
	if !changed || !errors.Is(err, ErrReferenceUnavailable) {
		t.Fatalf("changed reference was published: %v", err)
	}
}

func TestReferenceWithoutMatchesRetainsIdentityAndReportsUnreadableCandidates(t *testing.T) {
	root := t.TempDir()
	selected := filepath.Join(root, "selected.bin")
	write(t, selected, content(3, 2<<20))
	tr := referenceTree(t, root)
	result, err := FindReference(context.Background(), tr, volume.Firmlinks{}, tr.Root(), referenceID(t, tr, selected), nil)
	if err != nil || result.ReferencePath != selected || len(result.Groups) != 0 || result.Skipped != 0 {
		t.Fatalf("unique reference: %+v %v", result, err)
	}
	other := filepath.Join(root, "unreadable.bin")
	write(t, other, content(3, 2<<20))
	tr = referenceTree(t, root)
	if err := os.Remove(other); err != nil {
		t.Fatal(err)
	}
	result, err = FindReference(context.Background(), tr, volume.Firmlinks{}, tr.Root(), referenceID(t, tr, selected), nil)
	if err != nil || len(result.Groups) != 0 || result.Skipped != 1 {
		t.Fatalf("missing candidate: %+v %v", result, err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := FindReference(ctx, tr, volume.Firmlinks{}, tr.Root(), referenceID(t, tr, selected), nil); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancelled: %v", err)
	}
}
