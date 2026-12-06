package walk

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"syscall"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestVisitDirectoryMetadataDoesNotReadContentsOrFollowLinks(t *testing.T) {
	root := t.TempDir()
	path := filepath.Join(root, "small + é.txt")
	if err := os.WriteFile(path, []byte("private"), 0); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { os.Chmod(path, 0600) })
	sparse := filepath.Join(root, "sparse")
	f, err := os.Create(sparse)
	if err != nil {
		t.Fatal(err)
	}
	if err := f.Truncate(8 << 20); err != nil {
		t.Fatal(err)
	}
	f.Close()
	if err := os.Link(path, filepath.Join(root, "hardlink")); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(t.TempDir(), filepath.Join(root, "outside")); err != nil {
		t.Fatal(err)
	}
	got := map[string]DirectoryEntry{}
	if err := VisitDirectory(context.Background(), root, ".", func(e DirectoryEntry) error { got[e.Name] = e; return nil }); err != nil {
		t.Fatal(err)
	}
	if len(got) != 4 {
		t.Fatalf("entries: %+v", got)
	}
	for _, name := range []string{"small + é.txt", "sparse", "hardlink"} {
		fi, err := os.Lstat(filepath.Join(root, name))
		if err != nil {
			t.Fatal(err)
		}
		st := statFields(fi.Sys().(*syscall.Stat_t))
		e := got[name]
		if e.Err != nil || e.Kind != tree.KindFile || e.Alloc != st.alloc || e.Logical != st.logical || e.Ino != st.ino || e.Modified != st.mtime {
			t.Fatalf("%s: %+v vs %+v", name, e, st)
		}
	}
	if got["hardlink"].Reclaimable() != 0 || got["small + é.txt"].Reclaimable() != 0 {
		t.Fatal("hard links must not promise reclaimed blocks")
	}
	if got["sparse"].Logical != 8<<20 || got["sparse"].Alloc >= 1<<20 {
		t.Fatalf("sparse metadata: %+v", got["sparse"])
	}
	if got["outside"].Kind != tree.KindLink {
		t.Fatal("symlink was followed")
	}
	if err := VisitDirectory(context.Background(), root, "outside", func(DirectoryEntry) error { t.Fatal("escaped root"); return nil }); err == nil {
		t.Fatal("outside symlink accepted")
	}
	if err := VisitDirectory(context.Background(), root, "../", func(DirectoryEntry) error { return nil }); err == nil {
		t.Fatal("parent traversal accepted")
	}
	alias := filepath.Join(t.TempDir(), "alias")
	if err := os.Symlink(root, alias); err != nil {
		t.Fatal(err)
	}
	if err := VisitDirectory(context.Background(), alias, ".", func(DirectoryEntry) error { return nil }); err == nil {
		t.Fatal("replaced root symlink accepted")
	}
}

func TestVisitDirectoryStreamsBatchesAndCancels(t *testing.T) {
	root := t.TempDir()
	for i := range 9000 {
		f, err := os.Create(filepath.Join(root, fmt.Sprintf("entry-%05d", i)))
		if err != nil {
			t.Fatal(err)
		}
		f.Close()
	}
	seen := make(map[string]struct{}, 9000)
	if err := VisitDirectory(context.Background(), root, ".", func(e DirectoryEntry) error {
		if e.Err != nil {
			t.Fatal(e.Err)
		}
		if _, duplicate := seen[e.Name]; duplicate {
			t.Fatalf("duplicate entry %q", e.Name)
		}
		seen[e.Name] = struct{}{}
		return nil
	}); err != nil || len(seen) != 9000 {
		t.Fatalf("%d distinct entries: %v", len(seen), err)
	}
	for i := range 9000 {
		name := fmt.Sprintf("entry-%05d", i)
		if _, ok := seen[name]; !ok {
			t.Fatalf("missing %q", name)
		}
	}
	ctx, cancel := context.WithCancel(context.Background())
	count := 0
	err := VisitDirectory(ctx, root, ".", func(DirectoryEntry) error {
		count++
		if count == 150 {
			cancel()
		}
		return nil
	})
	if !errors.Is(err, context.Canceled) || count != 150 {
		t.Fatalf("cancel after %d entries: %v", count, err)
	}
	if err := VisitDirectory(ctx, root, ".", func(DirectoryEntry) error { t.Fatal("called after cancellation"); return nil }); !errors.Is(err, context.Canceled) {
		t.Fatal(err)
	}
}

func TestVisitDirectoryPreservesEntriesAcrossNestedReads(t *testing.T) {
	root := t.TempDir()
	read := func(dir string, visit func(DirectoryEntry) error) {
		t.Helper()
		if err := VisitDirectory(context.Background(), root, dir, visit); err != nil {
			t.Fatal(err)
		}
	}
	for _, dir := range []string{"outer", "inner"} {
		if err := os.Mkdir(filepath.Join(root, dir), 0700); err != nil {
			t.Fatal(err)
		}
	}
	want := make(map[string]bool)
	for i := range 12 {
		name := fmt.Sprintf("outer-%02d", i)
		if err := os.WriteFile(filepath.Join(root, "outer", name), nil, 0600); err != nil {
			t.Fatal(err)
		}
		want[name] = true
	}
	if err := os.WriteFile(filepath.Join(root, "inner", "inner-00"), []byte("data"), 0600); err != nil {
		t.Fatal(err)
	}
	var outer []DirectoryEntry
	read("outer", func(entry DirectoryEntry) error {
		outer = append(outer, entry)
		children := 0
		read("inner", func(child DirectoryEntry) error {
			children++
			if child.Name != "inner-00" || child.Logical != 4 {
				t.Fatalf("nested entry: %+v", child)
			}
			return nil
		})
		if children != 1 {
			t.Fatalf("nested visit returned %d entries", children)
		}
		return nil
	})
	for _, entry := range outer {
		if !want[entry.Name] || entry.Logical != 0 || entry.Err != nil {
			t.Fatalf("outer entry after nested reads: %+v", entry)
		}
		delete(want, entry.Name)
	}
	if len(want) != 0 {
		t.Fatalf("missing entries: %v", want)
	}
}
