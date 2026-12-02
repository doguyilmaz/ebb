package tree

import (
	"io"
	"strconv"
	"testing"
)

func BenchmarkSave(b *testing.B) {
	for _, dirs := range []int{5_000, 100_000} {
		b.Run(strconv.Itoa(dirs*11), func(b *testing.B) {
			tr := synthetic(dirs, 10)
			tr.Finish()
			b.ReportAllocs()
			for b.Loop() {
				if err := tr.Save(io.Discard); err != nil {
					b.Fatal(err)
				}
			}
		})
	}
}

func synthetic(dirs, files int) *Tree {
	tr := New("/r")
	tr.Write(func(w *Writer) {
		parent := tr.Root()
		for i := 0; i < dirs; i++ {
			if i%100 == 0 {
				parent = w.AddDir(tr.Root(), []byte("top"+strconv.Itoa(i)), 1, 0)
			}
			d := w.AddDir(parent, []byte("dir"+strconv.Itoa(i)), int64(i), 0)
			for j := 0; j < files; j++ {
				w.AddFile(d, []byte("file"+strconv.Itoa(j)), KindFile, uint64(j+1)<<20, uint64(j+1)<<20, uint64(j+1)<<20, int64(j), 0)
			}
		}
	})
	return tr
}

func BenchmarkBuild1M(b *testing.B) {
	for b.Loop() {
		synthetic(100_000, 10).Finish()
	}
}

func BenchmarkSlice(b *testing.B) {
	tr := synthetic(100_000, 10)
	tr.Finish()
	b.ResetTimer()
	for b.Loop() {
		tr.Slice(tr.Root(), 4, 0.005, 4000)
	}
}

func BenchmarkReclaimable(b *testing.B) {
	tr := synthetic(10_000, 10)
	tr.Write(func(w *Writer) {
		for i := 0; i < 200_000; i++ {
			d := ID(1 + i%10_000)
			w.Clone(uint64(i/2), 2, 1<<20, d)
		}
	})
	tr.Finish()
	b.ResetTimer()
	for b.Loop() {
		for d := ID(1); d < 1001; d++ {
			tr.Reclaimable(d)
		}
	}
}

// Native Browse requests four levels with no minimum share and 250 nodes.
func BenchmarkBrowseWideFolder(b *testing.B) {
	for _, width := range []int{32, 4096, 32768} {
		b.Run(strconv.Itoa(width), func(b *testing.B) {
			tr := New("/disk")
			tr.Write(func(w *Writer) {
				for i := range width {
					size := uint64(i%127+1) << 20
					w.AddFile(tr.Root(), []byte("Clip-"+strconv.Itoa(i)), KindFile, size, size, size, 1, 0)
				}
				w.AddSmall(tr.Root(), 100, 64<<20, 64<<20, 64<<20, 1)
			})
			tr.Finish()
			b.ReportAllocs()
			for b.Loop() {
				if got := len(tr.Slice(tr.Root(), 4, 0, 250).Children); got != min(width+1, 249) {
					b.Fatal(got)
				}
			}
		})
	}
}
