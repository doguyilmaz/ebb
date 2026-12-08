package tree

import (
	"fmt"
	"io"
	"strconv"
	"testing"
)

// Cover a previously sorted directory, one resized child, a listing received
// in name order (the builder prepends it), and mixed allocations.
func BenchmarkFinishWideFolder(b *testing.B) {
	for _, order := range []string{"sorted", "resized", "reverse", "mixed"} {
		b.Run(order, func(b *testing.B) {
			const width = 32768
			tr := New("/fixture")
			tr.Write(func(w *Writer) {
				for i := range width {
					size := uint64(4096)
					if order == "mixed" {
						size *= uint64(1 + i*173%509)
					}
					w.AddFile(tr.Root(), []byte(fmt.Sprintf("entry-%05d", i)), KindFile, size, size, size, 1, 0)
				}
			})
			if order == "sorted" || order == "resized" {
				tr.Finish()
			}
			if order == "resized" {
				tr.alloc[width/2] *= 2
			}
			head := tr.first[tr.Root()]
			next := append([]uint32(nil), tr.next...)
			b.ReportAllocs()
			for b.Loop() {
				b.StopTimer()
				tr.first[tr.Root()] = head
				copy(tr.next, next)
				b.StartTimer()
				tr.Finish()
			}
		})
	}
}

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
