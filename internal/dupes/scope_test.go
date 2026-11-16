package dupes

import (
	"context"
	"errors"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
)

func TestSearchScopeCannotEnterExcludedFolder(t *testing.T) {
	for _, name := range []string{"Library", "library", "node_modules", "NODE_MODULES", ".cache", "Tool.app", "Tool.APP", "Photos.photoslibrary"} {
		t.Run(name, func(t *testing.T) {
			root := t.TempDir()
			excluded := filepath.Join(root, name)
			nested := filepath.Join(excluded, "Contents")
			selected := filepath.Join(nested, "first.bin")
			data := content(5, 1<<20)
			write(t, selected, data)
			write(t, filepath.Join(nested, "second.bin"), data)
			tr := referenceTree(t, root)
			// A broad search already skips these files. Choosing a narrower
			// scope must not reclassify app-owned data as disposable copies.
			broad, err := Find(context.Background(), tr, volume.Firmlinks{}, tr.Root(), 1<<20, nil)
			if err != nil || len(broad.Groups) != 0 {
				t.Fatalf("broad search: %d groups, %v", len(broad.Groups), err)
			}
			for _, scope := range []string{excluded, nested} {
				id := referenceID(t, tr, scope)
				progress := 0
				result, err := Find(context.Background(), tr, volume.Firmlinks{}, id, 1<<20, func(Progress) { progress++ })
				if !errors.Is(err, ErrExcludedScope) || len(result.Groups) != 0 || progress != 0 {
					t.Errorf("excluded scope %s: %d groups, %d progress callbacks, %v", scope, len(result.Groups), progress, err)
				}
				result, err = FindReference(context.Background(), tr, volume.Firmlinks{}, id, referenceID(t, tr, selected), nil)
				if !errors.Is(err, ErrExcludedScope) || len(result.Groups) != 0 {
					t.Errorf("reference inside excluded scope: %d groups, %v", len(result.Groups), err)
				}
			}
			// Scanning the inner folder as its own root loses the excluded
			// ancestor from the tree, but must retain the same search policy.
			inner := referenceTree(t, nested)
			if result, err := Find(context.Background(), inner, volume.Firmlinks{}, inner.Root(), 1<<20, nil); !errors.Is(err, ErrExcludedScope) || len(result.Groups) != 0 {
				t.Errorf("excluded ancestor above scan root: %d groups, %v", len(result.Groups), err)
			}
		})
	}
}

func TestSearchScopeRetainsOrdinaryFoldersAndFileNames(t *testing.T) {
	root := t.TempDir()
	for _, name := range []string{"Library exports", "node_modules-backup", "Tool.app-backup", "Photos", "chapter.one"} {
		scope := filepath.Join(root, name)
		// Exclusions are for directories; a regular personal file named
		// Library or ending in .app must not exclude its parent folder.
		write(t, filepath.Join(scope, "Library"), content(2, 1<<20))
		write(t, filepath.Join(scope, "notes.app"), content(2, 1<<20))
	}
	tr := referenceTree(t, root)
	for _, id := range tr.Children(tr.Root()) {
		res, err := Find(context.Background(), tr, volume.Firmlinks{}, id, 1<<20, nil)
		if err != nil || len(res.Groups) != 1 || len(res.Groups[0].Copies) != 2 {
			t.Fatalf("ordinary folder %s: %+v, %v", tr.Path(id), res, err)
		}
	}
	file := referenceID(t, tr, filepath.Join(root, "Photos", "Library"))
	for _, id := range []tree.ID{file, tree.None} {
		if _, err := Find(context.Background(), tr, volume.Firmlinks{}, id, 1<<20, nil); !errors.Is(err, ErrInvalidScope) {
			t.Fatalf("non-directory scope: %v", err)
		}
	}
}
