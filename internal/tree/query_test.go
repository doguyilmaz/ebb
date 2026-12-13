package tree

import (
	"bufio"
	"bytes"
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"reflect"
	"slices"
	"testing"
)

func TestWriteColumnMatchesLegacyEncodingAcrossBufferBoundaries(t *testing.T) {
	columns := []any{
		[]uint16{0, 0xffff, 2, 3, 4, 5, 6, 7, 8, 9, 10},
		[]uint32{0, 0xffffffff, 2, 3, 4, 5},
		[]uint64{0, 1 << 63, 0xffffffffffffffff},
		[]int64{-1700000000, 1700000000, -1, 0},
		[]Kind{KindDir, KindFile, KindSmall},
		[]Flag{0, FlagProject, FlagClone | FlagShared},
	}
	var want, got bytes.Buffer
	writer := bufio.NewWriterSize(&got, 17)
	for _, column := range columns {
		if err := binary.Write(&want, binary.LittleEndian, column); err != nil {
			t.Fatal(err)
		}
		if err := writeColumn(writer, column); err != nil {
			t.Fatal(err)
		}
	}
	if err := writer.Flush(); err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(want.Bytes(), got.Bytes()) {
		t.Fatalf("tree column bytes changed: got %x, want %x", got.Bytes(), want.Bytes())
	}
	reader := bufio.NewReaderSize(&want, 17)
	for _, column := range columns {
		n := reflect.ValueOf(column).Len()
		decoded := reflect.MakeSlice(reflect.TypeOf(column), n, n).Interface()
		if err := readColumn(reader, decoded); err != nil {
			t.Fatal(err)
		}
		if !reflect.DeepEqual(column, decoded) {
			t.Fatalf("decoded %v, want %v", decoded, column)
		}
	}
}

func TestColumnRejectsBufferSmallerThanOneValue(t *testing.T) {
	w := bufio.NewWriterSize(io.Discard, 4)
	if err := writeColumn(w, []uint64{1}); !errors.Is(err, io.ErrShortBuffer) {
		t.Fatalf("expected a short buffer error, got %v", err)
	}
}

func filesTree() *Tree {
	tr := New("/r")
	tr.Write(func(w *Writer) {
		d := w.AddDir(tr.Root(), []byte("d"), 1, 0)
		w.AddFile(d, []byte("big.bin"), KindFile, 9<<20, 9<<20, 9<<20, 1, 0)
		w.AddFile(tr.Root(), []byte("mid.iso"), KindFile, 5<<20, 5<<20, 5<<20, 1, 0)
		w.AddFile(d, []byte("small.txt"), KindFile, 2<<20, 2<<20, 2<<20, 1, 0)
	})
	tr.Finish()
	return tr
}

func TestTopFiles(t *testing.T) {
	tr := filesTree()
	top := tr.Top(tr.Root(), 2)
	if len(top) != 2 || tr.Node(top[0]).Name != "big.bin" || tr.Node(top[1]).Name != "mid.iso" {
		t.Fatalf("top %v", top)
	}
	d, _ := tr.Lookup("/r/d")
	if top := tr.Top(d, 5); len(top) != 2 {
		t.Fatalf("top under d: %v", top)
	}
}

func TestTopFilesRetainsScopeAndTiesWhenPruning(t *testing.T) {
	tr := New("/SampleDisk")
	var scope, highest, laterBranch ID
	tr.Write(func(w *Writer) {
		scope = w.AddDir(tr.Root(), []byte("scope"), 0, 0)
		w.AddFile(tr.Root(), []byte("outside"), KindFile, 64<<20, 64<<20, 64<<20, 1, 0)
		highest = w.AddFile(scope, []byte("highest"), KindFile, 8<<20, 8<<20, 8<<20, 1, 0)
		w.AddFile(scope, []byte("too-recent"), KindFile, 10<<20, 10<<20, 10<<20, 5, 0)
		a := w.AddDir(scope, []byte("a"), 0, 0)
		b := w.AddDir(scope, []byte("b"), 0, FlagPartial)
		small := w.AddDir(scope, []byte("under-threshold"), 0, 0)
		w.AddSmall(small, 6, 64<<10, 64<<10, 64<<10, 1)
		w.AddFile(a, []byte("tie"), KindFile, 4<<20, 4<<20, 4<<20, 2, 0)
		laterBranch = w.AddFile(b, []byte("tie"), KindFile, 4<<20, 4<<20, 4<<20, 2, 0)
	})
	tr.Finish()
	got, err := tr.TopFiles(context.Background(), scope, 2, 4<<20, func(mtime int64) bool { return mtime < 5 })
	if want := []ID{highest, laterBranch}; err != nil || !slices.Equal(got, want) {
		t.Fatalf("ranked %v, want %v: %v", got, want, err)
	}
}

func TestTopFilesCancelsInsideOneWideDirectoryWithoutReturningPartialRows(t *testing.T) {
	tr := New("/SampleDisk")
	tr.Write(func(w *Writer) {
		for i := range 4096 {
			w.AddFile(tr.Root(), []byte(fmt.Sprint(i)), KindFile, 1<<20, 1<<20, 1<<20, 1, 0)
		}
	})
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	var checked int
	got, err := tr.TopFiles(ctx, tr.Root(), 4096, 1<<20, func(int64) bool {
		checked++
		cancel()
		return true
	})
	if !errors.Is(err, context.Canceled) || len(got) != 0 || checked == 0 || checked > 256 {
		t.Fatalf("canceled after %d checks, returned %d entries: %v", checked, len(got), err)
	}
}

func TestFindGlobAndSubstring(t *testing.T) {
	tr := filesTree()
	if got := tr.Find("*.bin", 10); len(got) != 1 || tr.Node(got[0]).Name != "big.bin" {
		t.Fatalf("glob %v", got)
	}
	if got := tr.Find("BIG", 10); len(got) != 1 {
		t.Fatalf("substring %v", got)
	}
	if got := tr.Find("i", 1); len(got) != 1 {
		t.Fatalf("limit %v", got)
	}
}

func TestWalkDirsSkipsSubtree(t *testing.T) {
	tr := New("/r")
	tr.Write(func(w *Writer) {
		a := w.AddDir(tr.Root(), []byte("a"), 1, 0)
		w.AddDir(a, []byte("deep"), 1, 0)
		w.AddDir(tr.Root(), []byte("b"), 1, 0)
	})
	var seen []string
	tr.WalkDirs(tr.Root(), func(n Node) bool {
		seen = append(seen, n.Name)
		return n.Name != "a"
	})
	if fmt.Sprint(seen) != "[/r b a]" && fmt.Sprint(seen) != "[/r a b]" {
		t.Fatalf("seen %v", seen)
	}
}

func TestWalkFilesKeepsTheSelectedSubtreeAndPrunesSkippedDirectories(t *testing.T) {
	tr := New("/SampleDisk")
	var scope, expected ID
	tr.Write(func(w *Writer) {
		scope = w.AddDir(tr.Root(), []byte("scope"), 10, 0)
		deeper := w.AddDir(scope, []byte("deeper"), 20, 0)
		expected = w.AddFile(deeper, []byte("candidate"), KindFile, 8192, 4096, 12000, 30, FlagClone)
		hidden := w.AddDir(deeper, []byte("hidden"), 40, 0)
		w.AddFile(hidden, []byte("excluded"), KindFile, 8192, 8192, 12000, 41, 0)
		w.AddFile(deeper, []byte("link"), KindLink, 0, 0, 12000, 42, 0)
		w.AddFile(tr.Root(), []byte("outside"), KindFile, 8192, 8192, 12000, 43, 0)
	})
	tr.Finish()
	var visited []FileEntry
	err := tr.WalkFiles(context.Background(), scope, func(name string) bool { return name != "hidden" },
		func(file FileEntry) { visited = append(visited, file) })
	want := []FileEntry{{ID: expected, Logical: 12000, Unique: 4096, Mtime: 30, Flags: FlagClone}}
	if err != nil || !slices.Equal(visited, want) {
		t.Fatalf("visited %v, want %v: %v", visited, want, err)
	}
}

func TestWalkFilesObservesCancellationInsideOneWideDirectory(t *testing.T) {
	tr := New("/SampleDisk")
	tr.Write(func(w *Writer) {
		for i := range 4096 {
			w.AddFile(tr.Root(), []byte(fmt.Sprint(i)), KindFile, 4096, 4096, 4096, 1, 0)
		}
	})
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	var visited int
	err := tr.WalkFiles(ctx, tr.Root(), func(string) bool { return true }, func(FileEntry) {
		visited++
		cancel()
	})
	if !errors.Is(err, context.Canceled) || visited == 0 || visited > 256 {
		t.Fatalf("cancellation visited %d files: %v", visited, err)
	}
}

func TestSliceMergesSmallSiblings(t *testing.T) {
	tr := New("/r")
	tr.Write(func(w *Writer) {
		for i, pct := range []uint64{90, 5, 3, 2} {
			w.AddFile(tr.Root(), []byte(fmt.Sprintf("f%d", i)), KindFile, pct<<20, pct<<20, pct<<20, 1, 0)
		}
	})
	tr.Finish()
	s := tr.Slice(tr.Root(), 1, 0.04, 100)
	if len(s.Children) != 3 {
		t.Fatalf("want 2 real children + other, got %d", len(s.Children))
	}
	other := s.Children[2]
	if other.Other != 2 || other.Alloc != 5<<20 || other.ID != None {
		t.Fatalf("other %+v", other)
	}
}

func TestSliceSmallFilesBucket(t *testing.T) {
	tr := New("/r")
	tr.Write(func(w *Writer) {
		w.AddFile(tr.Root(), []byte("f"), KindFile, 4<<20, 4<<20, 4<<20, 1, 0)
		w.AddSmall(tr.Root(), 10, 4<<20, 4<<20, 4<<20, 1)
	})
	tr.Finish()
	s := tr.Slice(tr.Root(), 1, 0.01, 100)
	var small *SliceNode
	for _, c := range s.Children {
		if c.Kind == KindSmall {
			small = c
		}
	}
	if small == nil || small.Files != 10 || small.Name != "10 small files" {
		t.Fatalf("small bucket missing: %+v", s.Children)
	}
}

func TestSliceBudget(t *testing.T) {
	tr := New("/r")
	tr.Write(func(w *Writer) {
		for i := 0; i < 5; i++ {
			d := w.AddDir(tr.Root(), []byte(fmt.Sprintf("d%d", i)), 1, 0)
			for j := 0; j < 200; j++ {
				w.AddFile(d, []byte(fmt.Sprintf("f%d", j)), KindFile, 1<<20, 1<<20, 1<<20, 1, 0)
			}
		}
	})
	tr.Finish()
	s := tr.Slice(tr.Root(), 3, 0, 10)
	count := 0
	var walk func(n *SliceNode)
	walk = func(n *SliceNode) {
		count++
		for _, c := range n.Children {
			walk(c)
		}
	}
	walk(s)
	if count > 10 {
		t.Fatalf("budget exceeded: %d nodes", count)
	}
	if len(s.Children) != 5 {
		t.Fatalf("depth 1 must be complete before depth 2: %d", len(s.Children))
	}
}

func TestSliceKeepsStableBudgetBoundaryAndAccountsForAllHiddenSiblings(t *testing.T) {
	tr := New("/disk")
	tr.Write(func(w *Writer) {
		for i, size := range []uint64{24, 32, 0, 17, 32, 64, 4, 2, 1, 32, 8, 8} {
			w.AddFile(tr.Root(), []byte(fmt.Sprintf("Clip-%02d", i)), KindFile, size, size/2, size*2, int64(i), 0)
		}
		w.AddSmall(tr.Root(), 9, 32, 32, 32, 2)
	})
	for _, finished := range []bool{false, true} {
		if finished {
			tr.Finish()
		}
		for _, share := range []float64{0, 0.05, 0.2} {
			full := tr.Slice(tr.Root(), 1, share, 100)
			for budget := 1; budget <= len(full.Children)+1; budget++ {
				got := tr.Slice(tr.Root(), 1, share, budget+1)
				want := full.Children
				if len(want) > budget {
					tail := &SliceNode{ID: None, Name: "other", Kind: KindOther}
					for _, row := range want[budget-1:] {
						tail.Alloc += row.Alloc
						tail.Unique += row.Unique
						tail.Files += row.Files
						tail.Other += max(1, row.Other)
					}
					want = append(slices.Clone(want[:budget-1]), tail)
				}
				if !reflect.DeepEqual(got.Children, want) {
					t.Fatalf("finished=%t share=%g budget=%d: map differs from stable full ranking", finished, share, budget)
				}
			}
		}
	}
}

func TestSaveLoadRoundTrip(t *testing.T) {
	tr := New("/r")
	var leaf ID
	tr.Write(func(w *Writer) {
		a := w.AddDir(tr.Root(), []byte("a"), 10, FlagProject)
		leaf = w.AddFile(a, []byte("é.bin"), KindFile, 3<<20, 1<<20, 3<<20, 20, FlagClone)
		w.AddSmall(a, 2, 100, 100, 90, 30)
		w.Link(9, 2, 3<<20, a)
	})
	tr.Finish()
	var buf bytes.Buffer
	if err := tr.Save(&buf); err != nil {
		t.Fatal(err)
	}
	got, err := Load(&buf)
	if err != nil {
		t.Fatal(err)
	}
	if got.Len() != tr.Len() || got.RootPath() != "/r" {
		t.Fatal("shape")
	}
	for id := ID(0); int(id) < tr.Len(); id++ {
		if got.Node(id) != tr.Node(id) {
			t.Fatalf("node %d: %+v != %+v", id, got.Node(id), tr.Node(id))
		}
	}
	if got.Path(leaf) != "/r/a/é.bin" || got.Reclaimable(tr.Root()) != tr.Reclaimable(tr.Root()) {
		t.Fatal("path or links lost")
	}
}

func TestSaveLoadAcrossColumnChunks(t *testing.T) {
	tr := synthetic(12_000, 10)
	var leaf ID
	tr.Write(func(w *Writer) {
		dir := w.AddDir(tr.Root(), []byte("arşiv"), -90, FlagProject)
		leaf = w.AddFile(dir, []byte("東京.bin"), KindFile, 8<<20, 2<<20, 9<<20, -45, FlagClone)
	})
	tr.Finish()
	var encoded bytes.Buffer
	if err := tr.Save(&encoded); err != nil {
		t.Fatal(err)
	}
	loaded, err := Load(&encoded)
	if err != nil {
		t.Fatal(err)
	}
	if loaded.Len() != tr.Len() || !slices.Equal(loaded.first, tr.first) || !slices.Equal(loaded.next, tr.next) || !slices.Equal(loaded.depth, tr.depth) {
		t.Fatal("saved tree structure changed")
	}
	for i := range tr.Len() {
		if want, got := tr.Node(ID(i)), loaded.Node(ID(i)); got != want {
			t.Fatalf("node %d: got %+v, want %+v", i, got, want)
		}
	}
	if loaded.Path(leaf) != "/r/arşiv/東京.bin" {
		t.Fatalf("saved path changed: %s", loaded.Path(leaf))
	}
}

func TestLoadLegacyRefreshWithSupersededFiles(t *testing.T) {
	tr, dir, _, kept := editTree()
	tr.Write(func(w *Writer) {
		// Older writers kept the detached files when a directory was relisted.
		w.ClearOwn(dir, 10)
		w.AddFile(dir, []byte("new"), KindFile, 1024, 1024, 1024, 11, 0)
		w.Link(7, 2, 4096, kept)
	})
	tr.FinishDirs([]ID{dir})
	var buf bytes.Buffer
	if err := tr.Save(&buf); err != nil {
		t.Fatal(err)
	}
	loaded, err := Load(&buf)
	if err != nil {
		t.Fatal(err)
	}
	if loaded.Len() != tr.Len()-1 {
		t.Fatalf("loaded %d records from %d including one superseded file", loaded.Len(), tr.Len())
	}
	if _, ok := loaded.Lookup("/r/d/f1"); ok {
		t.Fatal("superseded file is visible")
	}
	for _, path := range []string{"/r", "/r/d/new", "/r/d/s/f2", "/r/gone"} {
		before, ok := tr.Lookup(path)
		after, found := loaded.Lookup(path)
		if !ok || !found || tr.Reclaimable(before) != loaded.Reclaimable(after) || tr.Node(before).Files != loaded.Node(after).Files {
			t.Fatalf("changed live result for %s", path)
		}
	}
	if id, _ := loaded.Lookup("/r/gone"); loaded.links[7].first != id {
		t.Fatal("shared data group lost its counted location")
	}
}
