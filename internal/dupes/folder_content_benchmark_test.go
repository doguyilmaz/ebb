//go:build darwin

package dupes

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"os"
	"path/filepath"
	"testing"
)

// The real filesystem inventory is built once. The benchmark runs the app's
// folder content matching, including the parent proofs and exact hash passes.
func BenchmarkFolderContent(b *testing.B) {
	for _, scenario := range []struct {
		name              string
		copies, different int
	}{
		{"sample-rejects", 2, 94},
		{"full-matches", 48, 0},
	} {
		b.Run(scenario.name, func(b *testing.B) {
			root, err := filepath.EvalSymlinks(b.TempDir())
			if err != nil {
				b.Fatal(err)
			}
			const size = 1 << 20
			data := make([]byte, size)
			for i := range data {
				data[i] = byte(i*17 + 37)
			}
			wantHash := sha256.Sum256(data)
			for i := range scenario.copies + scenario.different {
				if i >= scenario.copies {
					data[0] = byte(i) ^ 37
				}
				if err := os.WriteFile(filepath.Join(root, fmt.Sprintf("clip-%03d.mov", i)), data, 0o600); err != nil {
					b.Fatal(err)
				}
			}
			ctx := context.Background()
			inventory, err := InspectFolder(ctx, root, nil)
			if err != nil || inventory.Summary().Files != uint64(scenario.copies+scenario.different) {
				b.Fatalf("fixture inventory: %v", err)
			}
			b.ReportAllocs()
			for b.Loop() {
				matches, err := inventory.Find(ctx, size, "", nil)
				if err != nil {
					b.Fatal(err)
				}
				result := matches.Snapshot()
				if len(result.Groups) != 1 || len(result.Groups[0].Copies) != scenario.copies ||
					result.Groups[0].Hash != hex.EncodeToString(wantHash[:]) || result.Hashed != scenario.copies || result.Skipped != 0 {
					b.Fatalf("unexpected exact matches: %d groups, %d hashed, %d skipped", len(result.Groups), result.Hashed, result.Skipped)
				}
			}
		})
	}
}

func BenchmarkFolderReviewRevalidation(b *testing.B) {
	root, err := filepath.EvalSymlinks(b.TempDir())
	if err != nil {
		b.Fatal(err)
	}
	ctx := b.Context()
	data := make([]byte, 1<<20)
	for i := range 65 {
		if err := os.WriteFile(filepath.Join(root, fmt.Sprintf("copy-%02d", i)), data, 0o600); err != nil {
			b.Fatal(err)
		}
	}
	inventory, err := InspectFolder(ctx, root, nil)
	if err != nil {
		b.Fatal(err)
	}
	matches, err := inventory.Find(ctx, 1<<20, "", nil)
	if err != nil {
		b.Fatal(err)
	}
	selection, err := matches.Selection(ctx, matches.result.Time, []string{filepath.Join(root, "copy-00")}, nil)
	if err != nil {
		b.Fatal(err)
	}
	selection, err = selection.BindOwner(func() error { return nil })
	if err != nil || len(selection.targets) != 64 {
		b.Fatalf("expected 64 targets: %v", err)
	}
	b.ReportAllocs()
	for b.Loop() {
		if err := selection.Revalidate(ctx); err != nil {
			b.Fatal(err)
		}
	}
}
