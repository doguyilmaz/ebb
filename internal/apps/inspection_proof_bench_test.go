package apps

import (
	"fmt"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// This measures binding choices already inspected. Discovery and file I/O are
// outside the timed loop, as they are when a person opens the review.
func BenchmarkAppInspectionProof(b *testing.B) {
	for _, count := range []int{16, 512} {
		b.Run(fmt.Sprint(count), func(b *testing.B) {
			i := Inspection{valid: true, scopes: map[string]*tree.Tree{}, proofs: map[string]walk.InspectionLocation{}}
			scope := tree.New("/fixture")
			paths := make([]string, count)
			for index := range paths {
				path := fmt.Sprintf("/fixture/data-%03d", index)
				size := uint64(index + 1)
				i.report.Locations = append(i.report.Locations, InspectedLocation{
					RelatedLocation: RelatedLocation{Path: path}, Role: "data", State: "measured", Bytes: &size, Alloc: &size,
				})
				i.scopes[path] = scope
				i.proofs[path] = walk.InspectionLocation{}
				paths[index] = path
			}
			b.ReportAllocs()
			for b.Loop() {
				_, _, proof, err := i.ReviewSelection(paths)
				if err != nil || len(proof.measurements) != count || proof.measurements[paths[count-1]].bytes != uint64(count) {
					b.Fatal("unexpected selection measurement", err)
				}
			}
		})
	}
}
