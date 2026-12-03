package walk

import (
	"bytes"
	"context"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/tree"
)

// flat lists every node by path with what a scan reports for it.
func flat(t *tree.Tree) map[string]string {
	out := map[string]string{}
	var walk func(id tree.ID)
	walk = func(id tree.ID) {
		n := t.Node(id)
		out[t.Path(id)] = fmt.Sprintf("kind=%d alloc=%d unique=%d files=%d small=%d", n.Kind, n.Alloc, n.Unique, n.Files, n.SmallCount)
		for _, c := range t.Children(id) {
			walk(c)
		}
	}
	walk(t.Root())
	return out
}

func sameTree(t *testing.T, got, want *tree.Tree) {
	t.Helper()
	g, w := flat(got), flat(want)
	var diff []string
	for p, v := range w {
		if g[p] != v {
			diff = append(diff, fmt.Sprintf("%s: got %q want %q", p, g[p], v))
		}
	}
	for p := range g {
		if _, ok := w[p]; !ok {
			diff = append(diff, p+": should be gone")
		}
	}
	slices.Sort(diff)
	if len(diff) > 0 {
		t.Fatalf("updated tree differs from a fresh scan:\n%s", fmt.Sprint(diff))
	}
}

func update(t *testing.T, tr *tree.Tree, dirs, subtrees []string) {
	t.Helper()
	if _, err := Update(context.Background(), tr, dirs, subtrees, Options{}); err != nil {
		t.Fatal(err)
	}
}

func TestUpdateEqualsFullScan(t *testing.T) {
	root := fixture(t)
	before := scan(t, root, Options{}).Tree
	mkfile(t, filepath.Join(root, "a", "new.bin"), 5<<20)
	if err := os.Remove(filepath.Join(root, "a", "b", "s2")); err != nil {
		t.Fatal(err)
	}
	mkfile(t, filepath.Join(root, "a", "b", "s1"), 9000)
	mkfile(t, filepath.Join(root, "fresh", "deep", "x.bin"), 2<<20)
	mkfile(t, filepath.Join(root, "fresh", "y"), 100)
	if err := os.RemoveAll(filepath.Join(root, "été")); err != nil {
		t.Fatal(err)
	}
	// Events name the folders whose listing changed; "fresh/deep" is not in the old tree at all.
	update(t, before, []string{filepath.Join(root, "a"), filepath.Join(root, "a", "b"), root, filepath.Join(root, "fresh", "deep")}, nil)
	sameTree(t, before, scan(t, root, Options{}).Tree)
	if got := before.Find("with space", 10); len(got) != 0 {
		t.Fatal("search finds a removed file")
	}
}

func TestUpdateSubtreeRescansBelow(t *testing.T) {
	root := fixture(t)
	before := scan(t, root, Options{}).Tree
	mkfile(t, filepath.Join(root, "proj", "node_modules", "x", "lib", "big.js"), 3<<20)
	mkfile(t, filepath.Join(root, "proj", "node_modules", "x", "index.js"), 7000)
	update(t, before, nil, []string{filepath.Join(root, "proj")})
	sameTree(t, before, scan(t, root, Options{}).Tree)
}

func TestUpdateKeepsHardlinksCountedOnce(t *testing.T) {
	root := fixture(t)
	before := scan(t, root, Options{}).Tree
	mkfile(t, filepath.Join(root, "linked", "other"), 100)
	update(t, before, []string{filepath.Join(root, "linked")}, nil)
	sameTree(t, before, scan(t, root, Options{}).Tree)
}

func TestRepeatedFileRefreshKeepsOnlyCurrentRecords(t *testing.T) {
	root := fixture(t)
	dir := filepath.Join(root, "a")
	published := scan(t, root, Options{}).Tree
	if err := os.Rename(filepath.Join(dir, "big.bin"), filepath.Join(dir, "renamed.bin")); err != nil {
		t.Fatal(err)
	}
	fresh := scan(t, root, Options{}).Tree
	for i := range 4 {
		working := published.Copy()
		update(t, working, []string{dir}, nil)
		sameTree(t, working, fresh)
		if got := working.Len(); got != fresh.Len() {
			t.Fatalf("refresh %d retained %d records for %d live nodes", i+1, got, fresh.Len())
		}
		if i == 0 {
			if _, ok := published.Lookup(filepath.Join(dir, "big.bin")); !ok {
				t.Fatal("working refresh changed the published tree")
			}
		}
		var saved bytes.Buffer
		if err := working.Save(&saved); err != nil {
			t.Fatal(err)
		}
		var err error
		published, err = tree.Load(&saved)
		if err != nil {
			t.Fatal(err)
		}
		sameTree(t, published, fresh)
	}
}

func TestEmptyUpdateReportsNoDirectoryWork(t *testing.T) {
	root := fixture(t)
	before := scan(t, root, Options{}).Tree
	res, err := Update(context.Background(), before, nil, nil, Options{})
	if err != nil {
		t.Fatal(err)
	}
	if res.Dirs != 0 || res.Files != 0 {
		t.Fatalf("empty changes read no folders or files, got %d/%d", res.Dirs, res.Files)
	}
}

func TestUpdateCountsEveryInitialFolderJob(t *testing.T) {
	root := t.TempDir()
	first, second := filepath.Join(root, "first"), filepath.Join(root, "second")
	for _, path := range []string{first, second} {
		if err := os.Mkdir(path, 0700); err != nil {
			t.Fatal(err)
		}
	}
	before := scan(t, root, Options{}).Tree
	res, err := Update(context.Background(), before, []string{first, second}, nil, Options{})
	if err != nil {
		t.Fatal(err)
	}
	if res.Dirs != 2 {
		t.Fatalf("two initial folder jobs should report two, got %d", res.Dirs)
	}
}

func TestUpdateRecomputesDirectoryAgesAfterDeletingNewestFile(t *testing.T) {
	for _, reader := range []string{"", "generic"} {
		t.Run("reader="+reader, func(t *testing.T) {
			root := t.TempDir()
			parent := filepath.Join(root, "parent")
			folder := filepath.Join(parent, "album")
			file := filepath.Join(folder, "newest.png")
			mkfile(t, file, 2<<20)
			setTime := func(path string, seconds int64) {
				stamp := time.Unix(seconds, 0)
				if err := os.Chtimes(path, stamp, stamp); err != nil {
					t.Fatal(err)
				}
			}
			setTime(file, 1_900_000_000)
			setTime(folder, 1_700_000_000)
			setTime(parent, 1_700_000_000)
			before := scan(t, root, Options{Reader: reader}).Tree
			if err := os.Remove(file); err != nil {
				t.Fatal(err)
			}
			setTime(folder, 1_800_000_000)
			if _, err := Update(context.Background(), before, []string{folder}, nil, Options{Reader: reader}); err != nil {
				t.Fatal(err)
			}
			fresh := scan(t, root, Options{Reader: reader}).Tree
			for _, path := range []string{root, parent, folder} {
				oldID, ok := before.Lookup(path)
				newID, found := fresh.Lookup(path)
				if !ok || !found {
					t.Fatal("missing directory", path)
				}
				got, want := before.Node(oldID), fresh.Node(newID)
				got.ID, got.Parent, want.ID, want.Parent = 0, 0, 0, 0
				if got != want {
					t.Fatalf("directory age at %s: updated %+v, full %+v", path, got, want)
				}
			}
		})
	}
}
