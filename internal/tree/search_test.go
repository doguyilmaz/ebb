package tree

import (
	"bytes"
	"cmp"
	"context"
	"errors"
	"slices"
	"strings"
	"testing"
)

func TestFindLargestMatchesFullSortAcrossNamesAndLimits(t *testing.T) {
	tr := synthetic(200, 10)
	tr.Write(func(w *Writer) {
		for i, name := range []string{"Álbum.bin", "İstanbul", "Σignal", "ſignal", "Kelvin", "UPPER.BIN", "é.bin", "É.bin", "東京.bin", "[log]?01.bin", "tag-62.final.bin", string([]byte{'x', 0xff, '.', 'b', 'i', 'n'})} {
			w.AddFile(tr.Root(), []byte(name), KindFile, uint64(i+1), 0, 0, 1, 0)
		}
	})
	tr.Finish()
	for _, pattern := range []string{"", "file", "FILE", "dir", "*.bin", "*.BIN", "file*", "f*0", "*0", "*", "**", "*/*", "?ignal", "[", "é", "İ", "k", "s", "σ", "\ufffd", "missing",
		"tag-[6-9]?*.bin", "*[^A-Z]??.bin", "*??.bin", "**[Éé].bin", "*東?.bin", "\\[log]\\?[0-9][0-9].bin"} {
		all := tr.Find(pattern, tr.Len())
		slices.SortFunc(all, func(a, b ID) int {
			if c := cmp.Compare(tr.Node(b).Alloc, tr.Node(a).Alloc); c != 0 {
				return c
			}
			return cmp.Compare(a, b)
		})
		for _, limit := range []int{0, 1, 5, 30, tr.Len() + 10} {
			got, err := tr.FindLargest(context.Background(), pattern, limit)
			want := all[:min(limit, len(all))]
			if err != nil || !slices.Equal(got, want) {
				t.Fatalf("pattern %q, limit %d: got %v, error %v; want %v", pattern, limit, got, err, want)
			}
		}
	}
}

func TestFindLargestSkipsDetachedSubtreesBeforeCompaction(t *testing.T) {
	tr, _, _, gone := editTree()
	tr.Write(func(w *Writer) { w.Remove(gone) })
	got, err := tr.FindLargest(context.Background(), "", 100)
	if err != nil {
		t.Fatal(err)
	}
	for _, id := range got {
		if name := tr.Node(id).Name; name == "gone" || name == "g" {
			t.Fatalf("detached node returned: %s", name)
		}
		if _, ok := tr.Lookup(tr.Path(id)); !ok {
			t.Fatalf("unreachable result %d", id)
		}
	}
}

func TestFindLargestCancelsBeforeAndDuringTraversalWithoutPartialResults(t *testing.T) {
	tr := synthetic(200, 10)
	for _, after := range []int{1, 4} {
		ctx, cancel := context.WithCancel(context.Background())
		counted := &cancelSearchContext{Context: ctx, cancel: cancel, after: after}
		got, err := tr.FindLargest(counted, "file", 30)
		cancel()
		if !errors.Is(err, context.Canceled) || len(got) != 0 {
			t.Fatalf("cancel after %d checks: results %v, error %v", after, got, err)
		}
		// Cancellation must release the read lock for later tree changes.
		tr.Write(func(w *Writer) { w.AddDir(tr.Root(), []byte("after-cancel"), 1, 0) })
	}
}

func TestSearchLoweringMatchesBytesToLower(t *testing.T) {
	var buffer []byte
	for _, name := range [][]byte{[]byte("aBC-123"), []byte("İΣKſÉ"), {0xff, 'A', 0xc0, 0x80}, []byte(""), []byte("another-name")} {
		buffer = appendLowerName(buffer[:0], name)
		if want := bytes.ToLower(name); !bytes.Equal(buffer, want) {
			t.Fatalf("name %q: got %q, want %q", name, buffer, want)
		}
	}
}

func FuzzPlainSearchContainsMatchesBytesToLower(f *testing.F) {
	for _, seed := range [][2]string{
		{"part-cache-tail", "cache"}, {"part-CACHE-tail", "CACHE"}, {"name.HEIC", "zip"},
		{"notes-Kelvin", "kelvin"}, {"AİLE-İSTANBUL", "istanbul"}, {"UPPER東京.bin", "東京"},
		{"archive-\xff.bin", "\ufffd.bin"}, {"archive-\xc0\x80.bin", "\xc0"}, {"", ""},
	} {
		f.Add(seed[0], seed[1])
	}
	f.Fuzz(func(t *testing.T, name, query string) {
		if len(name) > 1024 || len(query) > 1024 {
			return
		}
		needle := []byte(strings.ToLower(query))
		input := []byte(name)
		folded := []byte("buffer left by a previous match")
		got := searchNameContains(input, needle, isSearchASCII(needle), &folded)
		if want := bytes.Contains(bytes.ToLower(input), needle); got != want || string(input) != name {
			t.Fatalf("name %q, query %q: got %v, want %v; input %q", name, query, got, want, input)
		}
	})
}

type cancelSearchContext struct {
	context.Context
	cancel context.CancelFunc
	after  int
}

func (c *cancelSearchContext) Err() error {
	c.after--
	if c.after == 0 {
		c.cancel()
	}
	return c.Context.Err()
}
