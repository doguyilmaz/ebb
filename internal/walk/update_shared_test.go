package walk

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"strconv"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestRefreshFoldedHardlinksMatchesFullScan(t *testing.T) {
	for _, tc := range []string{"same directory", "split directories", "outside scan", "new link to untouched file"} {
		t.Run(tc, func(t *testing.T) {
			base := t.TempDir()
			root := filepath.Join(base, "scan")
			left, right := filepath.Join(root, "left"), filepath.Join(root, "right")
			if tc == "same directory" {
				right = left
			}
			if tc == "outside scan" {
				right = filepath.Join(base, "outside")
			}
			for _, dir := range []string{left, right} {
				if err := os.MkdirAll(dir, 0700); err != nil {
					t.Fatal(err)
				}
			}
			const groups = 160
			pair := func(i int) (string, string) {
				return filepath.Join(left, "a"+strconv.Itoa(i)), filepath.Join(right, "b"+strconv.Itoa(i))
			}
			for i := range groups {
				a, b := pair(i)
				mkfile(t, a, 1024)
				if tc != "new link to untouched file" {
					if err := os.Link(a, b); err != nil {
						t.Fatal(err)
					}
				}
			}
			baseline := scan(t, root, Options{Threads: 1}).Tree
			for i := range groups - 2 {
				a, b := pair(i)
				if tc == "new link to untouched file" {
					if err := os.Link(a, b); err != nil {
						t.Fatal(err)
					}
				} else {
					if err := os.Remove(a); err != nil {
						t.Fatal(err)
					}
					if tc == "same directory" {
						if err := os.Remove(b); err != nil {
							t.Fatal(err)
						}
					}
				}
			}
			changed := left
			if tc == "new link to untouched file" {
				changed = right
			}
			res, err := Update(context.Background(), baseline.Copy(), []string{changed}, nil, Options{Threads: 1})
			if err != nil {
				t.Fatal(err)
			}
			fresh := scan(t, root, Options{Threads: 1}).Tree
			rootNode, want := res.Tree.Node(0), fresh.Node(0)
			if rootNode.Alloc != want.Alloc || rootNode.Unique != want.Unique || rootNode.Files != want.Files || res.Tree.Reclaimable(0) != fresh.Reclaimable(0) {
				t.Fatalf("updated %+v (%d reclaimable); full %+v (%d reclaimable)", rootNode, res.Tree.Reclaimable(0), want, fresh.Reclaimable(0))
			}
			var data bytes.Buffer
			if err := res.Tree.Save(&data); err != nil {
				t.Fatal(err)
			}
			loaded, err := tree.Load(&data)
			if err != nil {
				t.Fatal(err)
			}
			for _, dir := range []string{root, left, right} {
				id, ok := loaded.Lookup(dir)
				if !ok {
					continue
				}
				other, ok := fresh.Lookup(dir)
				if !ok {
					t.Fatal(dir)
				}
				if loaded.Reclaimable(id) != fresh.Reclaimable(other) {
					t.Fatalf("wrong reclaimable size in %s", dir)
				}
			}
		})
	}
}

func TestIndependentSharedFoldersRefreshOnlyChangedListings(t *testing.T) {
	root := t.TempDir()
	for _, dir := range []string{"a", "b", "unrelated"} {
		path := filepath.Join(root, dir, "original")
		mkfile(t, path, 4096)
		if dir != "unrelated" {
			if err := os.Link(path, path+".linked"); err != nil {
				t.Fatal(err)
			}
		}
	}
	tr := scan(t, root, Options{}).Tree
	for _, name := range []string{"a", "unrelated", "b"} {
		dir := filepath.Join(root, name)
		mkfile(t, filepath.Join(dir, "extra"), 4096)
		r, err := UpdateWith(context.Background(), tr, []string{dir}, nil, Options{}, 0, nil)
		if err != nil || r.Dirs != 1 {
			t.Fatalf("%s should use one listing: %+v %v", dir, r, err)
		}
		fresh := scan(t, root, Options{}).Tree
		sameTree(t, r.Tree, fresh)
		if r.Tree.Reclaimable(0) != fresh.Reclaimable(0) {
			t.Fatal("wrong shared size")
		}
	}
	var buf bytes.Buffer
	if err := tr.Save(&buf); err != nil {
		t.Fatal(err)
	}
	reloaded, err := tree.Load(&buf)
	if err != nil {
		t.Fatal(err)
	}
	noop, err := UpdateWith(context.Background(), reloaded, nil, nil, Options{}, 0, nil)
	if err != nil || noop.Dirs != 0 {
		t.Fatalf("unchanged saved scan: %+v %v", noop, err)
	}
	dir := filepath.Join(root, "a")
	if _, err := UpdateWith(context.Background(), reloaded.Copy(), []string{dir}, nil, Options{}, 0, nil); !errors.Is(err, ErrSharedUpdateNeedsFull) {
		t.Fatalf("saved scan without member directories: %v", err)
	}
	result, err := Update(context.Background(), reloaded.Copy(), []string{dir}, nil, Options{})
	if err != nil {
		t.Fatal(err)
	}
	sameTree(t, result.Tree, tr)
}
