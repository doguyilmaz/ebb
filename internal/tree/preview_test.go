package tree

import (
	"context"
	"testing"
)

func TestPreviewRanksGrowingFoldersWithoutPublishingFileNames(t *testing.T) {
	ctx := context.Background()
	tr := New("/fixture")
	var first, file ID
	tr.Write(func(w *Writer) {
		if tr.Preview(ctx, 0, "") != nil {
			t.Fatal("preview waited on writer")
		}
		for i := range 10 {
			id := w.AddDir(0, []byte{byte('a' + i)}, 0, 0)
			if i == 0 {
				first = id
			}
			w.AddSmall(id, 1, uint64(i), uint64(i), uint64(i), 0)
		}
		file = w.AddFile(0, []byte("private-file"), KindFile, 1000, 1000, 1000, 0, 0)
	})
	prev := tr.Preview(ctx, 0, "")
	if prev == nil || prev.Matches != 9 || len(prev.Folders) != 5 || prev.Bytes != 1045 || prev.Files != 11 {
		t.Fatal(prev)
	}
	if found := tr.Preview(ctx, 0, "B"); found.Matches != 1 || found.Bytes != prev.Bytes || found.Folders[0].Name != "b" {
		t.Fatal("filter did not search beyond the first five entries")
	}
	for i, row := range prev.Folders {
		if row.Bytes != uint64(9-i) {
			t.Fatal(prev.Folders)
		}
	}
	tr.Write(func(w *Writer) { w.AddSmall(first, 1, 50, 50, 50, 0) })
	if got := tr.Preview(ctx, 0, ""); got.Folders[0].ID != first || prev.Folders[0].Bytes != 9 {
		t.Fatal(got)
	}
	if got := tr.Preview(ctx, first, ""); got.Bytes != 50 || got.Files != 2 || len(got.Folders) != 0 {
		t.Fatal(got)
	}
	if tr.Preview(ctx, None, "") != nil || tr.Preview(ctx, file, "") != nil {
		t.Fatal("accepted invalid folder")
	}
	cancelled, cancel := context.WithCancel(ctx)
	cancel()
	if tr.Preview(cancelled, 0, "") != nil {
		t.Fatal("preview after cancellation")
	}
}

func TestPreviewKeepsEarlierFoldersOnTies(t *testing.T) {
	tr := New("/fixture")
	add := func(w *Writer, name byte) {
		id := w.AddDir(0, []byte{name}, 0, 0)
		w.AddSmall(id, 1, 1, 1, 1, 0)
	}
	tr.Write(func(w *Writer) {
		for i := range 5 {
			add(w, byte('a'+i))
		}
	})
	before := tr.Preview(t.Context(), 0, "")
	tr.Write(func(w *Writer) { add(w, 'z') })
	after := tr.Preview(t.Context(), 0, "")
	if before.Matches != 5 || after.Matches != 6 || len(after.Folders) != 5 {
		t.Fatal("wrong match count")
	}
	for i, row := range after.Folders {
		if before.Folders[i] != row {
			t.Fatal("new tie displaced an existing folder")
		}
	}
}
