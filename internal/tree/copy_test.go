package tree

import "testing"

func TestWorkingCopyEditsAndCompactionKeepPublishedNodesStable(t *testing.T) {
	source := New("/snapshot")
	var dir, file ID
	source.Write(func(w *Writer) {
		dir = w.AddDir(source.Root(), []byte("Folder"), 3, FlagProject)
		file = w.AddFile(dir, []byte("data"), KindFile, 4096, 4096, 8192, 4, 0)
		w.AddSmall(dir, 2, 8192, 8192, 12000, 5)
	})
	source.Finish()
	expected := source.Node(file)
	copy := source.Copy()
	copy.Write(func(w *Writer) { w.Remove(dir); w.AddDir(copy.Root(), []byte("Replacement"), 6, 0) })
	copy.Compact()
	if got := source.Node(file); got != expected {
		t.Fatalf("published node changed: %+v", got)
	}
	if _, ok := source.Lookup("/snapshot/Folder/data"); !ok {
		t.Fatal("published paths changed")
	}
	if _, ok := copy.Lookup("/snapshot/Folder"); ok {
		t.Fatal("working removal did not apply")
	}
	if _, ok := copy.Lookup("/snapshot/Replacement"); !ok {
		t.Fatal("working addition missing")
	}
}

func TestWorkingCopyDoesNotShareMutableHardlinkOrCloneGroups(t *testing.T) {
	for _, clone := range []bool{false, true} {
		t.Run(map[bool]string{false: "hardlink", true: "clone"}[clone], func(t *testing.T) {
			source := New("/snapshot")
			var first, second ID
			source.Write(func(w *Writer) {
				first = w.AddDir(source.Root(), []byte("First"), 1, 0)
				second = w.AddDir(source.Root(), []byte("Second"), 1, 0)
				if clone {
					w.Clone(9, 2, 4096, first)
				} else {
					w.Link(9, 2, 4096, first)
				}
				w.AddFile(first, []byte("data"), KindFile, 4096, 4096, 4096, 1, 0)
			})
			working := source.Copy()
			working.Write(func(w *Writer) {
				if clone {
					w.Clone(9, 2, 4096, second)
				} else {
					w.Link(9, 2, 4096, second)
				}
			})
			if got := source.Reclaimable(source.Root()); got != 0 {
				t.Fatalf("copy changed published sharing account: %d", got)
			}
			if got := working.Reclaimable(working.Root()); got != 4096 {
				t.Fatalf("copy did not update its own sharing account: %d", got)
			}
		})
	}
}

func BenchmarkWorkingCopy1M(b *testing.B) {
	source := synthetic(100000, 10)
	source.Finish()
	b.ReportAllocs()
	b.ResetTimer()
	for b.Loop() {
		copy := source.Copy()
		if copy.Len() != source.Len() {
			b.Fatal("lost nodes")
		}
	}
	b.ReportMetric(float64(source.Len()), "nodes")
}
