package tree

import "testing"

func TestDirectoryCountFollowsAttachedFoldersBeforeAndAfterCompaction(t *testing.T) {
	tr := New("/scan")
	var removed ID
	tr.Write(func(w *Writer) {
		removed = w.AddDir(tr.Root(), []byte("remove"), 1, 0)
		w.AddDir(removed, []byte("nested"), 1, 0)
		w.AddDir(tr.Root(), []byte("unreadable"), 1, FlagDenied)
		w.AddDir(tr.Root(), []byte("mount"), 1, FlagMount)
		w.AddFile(tr.Root(), []byte("file"), KindFile, 4096, 4096, 4096, 1, 0)
	})
	if got := tr.DirectoryCount(); got != 5 {
		t.Fatalf("directory entries: %d", got)
	}
	tr.Write(func(w *Writer) { w.Remove(removed) })
	if got := tr.DirectoryCount(); got != 3 {
		t.Fatalf("detached subtree counted: %d", got)
	}
	tr.Compact()
	if got := tr.DirectoryCount(); got != 3 {
		t.Fatalf("compaction changed count: %d", got)
	}
}

func BenchmarkDirectoryCount1M(b *testing.B) {
	tr := synthetic(100000, 10)
	b.ReportAllocs()
	b.ResetTimer()
	for b.Loop() {
		if got := tr.DirectoryCount(); got != 101001 {
			b.Fatal(got)
		}
	}
	b.ReportMetric(float64(tr.Len()), "nodes")
}
