package dupes

import (
	"context"
	"strconv"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
)

// Only the two equal-sized candidates reach this synthetic content reader.
// Real content and identity checks are covered by the filesystem tests.
func BenchmarkSavedScanCandidates(b *testing.B) {
	for _, layout := range []struct {
		name           string
		folders, files int
		minSize        uint64
	}{
		{"wide", 1, 250_000, 3 << 20},
		{"many-folders", 50_000, 5, 3 << 20},
		{"eligible-wide", 1, 250_000, 2 << 20},
		{"eligible-many-folders", 50_000, 5, 2 << 20},
	} {
		b.Run(layout.name, func(b *testing.B) {
			tr := tree.New("/SampleDisk")
			tr.Write(func(w *tree.Writer) {
				for index := range layout.folders {
					dir := w.AddDir(tr.Root(), []byte("folder-"+strconv.Itoa(index)), 1, 0)
					for file := range layout.files {
						size := uint64((2 << 20) + index*layout.files + file)
						w.AddFile(dir, []byte("file-"+strconv.Itoa(file)+".mov"), tree.KindFile, size, size, size, 1, 0)
					}
				}
				for _, name := range []string{"copy-a", "copy-b"} {
					w.AddFile(tr.Root(), []byte(name), tree.KindFile, 3<<20, 3<<20, 3<<20, 1, 0)
				}
			})
			tr.Finish()
			b.ReportAllocs()
			for b.Loop() {
				result, err := findWithReader(context.Background(), tr, volume.Firmlinks{}, tr.Root(), layout.minSize, tree.None, nil,
					func(_ context.Context, candidate *cand, _ bool, _ *digestBuffer) (string, error) {
						candidate.hash = "fixture"
						return candidate.hash, nil
					})
				if err != nil || result.Hashed != 2 || len(result.Groups) != 1 || len(result.Groups[0].Copies) != 2 {
					b.Fatalf("duplicate candidates changed: %+v %v", result, err)
				}
			}
		})
	}
}
