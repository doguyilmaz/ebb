package app

import (
	"strconv"
	"testing"

	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
)

func BenchmarkPersistScan(b *testing.B) {
	a := &App{Env: &sys.Fake{HomeDir: b.TempDir()}}
	tr := tree.New("/fixture")
	tr.Write(func(w *tree.Writer) {
		for i := range 60_000 {
			dir := w.AddDir(tr.Root(), strconv.AppendInt([]byte("work-"), int64(i), 10), int64(i), 0)
			for j := range 8 {
				id := uint64(i*8 + j)
				name := strconv.AppendUint([]byte("asset-"), id*0x9e3779b97f4a7c15, 36)
				size := (id%4096 + 256) << 12
				w.AddFile(dir, name, tree.KindFile, size, size, size, int64(id), 0)
			}
		}
	})
	tr.Finish()
	result := &ScanResult{Tree: tr}
	b.ReportAllocs()
	for b.Loop() {
		if _, err := a.saveLast(result); err != nil {
			b.Fatal(err)
		}
	}
}
