package tree

import (
	"context"
	"strconv"
	"testing"
)

func BenchmarkTopRecordedFiles(b *testing.B) {
	for _, fixture := range []string{"mostly-folded", "dense", "wide"} {
		b.Run(fixture, func(b *testing.B) {
			tr := New("/SampleDisk")
			tr.Write(func(w *Writer) {
				for i := range 20_000 {
					parent := tr.Root()
					if fixture != "wide" {
						parent = w.AddDir(parent, []byte(strconv.Itoa(i)), 1, 0)
					}
					for j := range 6 {
						if fixture == "mostly-folded" && i >= 40 {
							dir := w.AddDir(parent, []byte(strconv.Itoa(j)), 1, 0)
							w.AddSmall(dir, 8, 64<<10, 64<<10, 64<<10, 1)
							continue
						}
						name := strconv.Itoa(i*6 + j)
						size := uint64(1+i%7) << 20
						w.AddFile(parent, []byte(name), KindFile, size, size, size, int64(j), 0)
					}
				}
			})
			tr.Finish()
			b.ReportAllocs()
			ctx, cancel := context.WithCancel(context.Background())
			defer cancel()
			for b.Loop() {
				got, err := tr.TopFiles(ctx, tr.Root(), 200, 1<<20, func(mtime int64) bool { return mtime < 5 })
				if len(got) != 200 || err != nil {
					b.Fatalf("returned %d files, want 200: %v", len(got), err)
				}
			}
		})
	}
}
