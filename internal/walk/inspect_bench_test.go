package walk

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
)

func BenchmarkInspectSelectedLocations(b *testing.B) {
	root := b.TempDir()
	app := filepath.Join(root, "Applications", "Studio.app")
	cache := filepath.Join(root, "Library", "Caches", "com.example.Studio")
	pref := filepath.Join(root, "Library", "Preferences", "com.example.Studio.plist")
	write := func(path string) {
		b.Helper()
		if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
			b.Fatal(err)
		}
		if err := os.WriteFile(path, make([]byte, 4096), 0o644); err != nil {
			b.Fatal(err)
		}
	}
	for i := range 32 {
		write(filepath.Join(app, "Contents", fmt.Sprintf("file-%d", i)))
	}
	for i := range 16 {
		write(filepath.Join(cache, fmt.Sprintf("file-%d", i)))
	}
	write(pref)
	for dir := range 200 {
		for file := range 10 {
			write(filepath.Join(root, "unrelated", fmt.Sprint(dir), fmt.Sprint(file)))
		}
	}
	for _, scoped := range []bool{false, true} {
		name := "full"
		if scoped {
			name = "selected"
		}
		b.Run(name, func(b *testing.B) {
			b.ReportAllocs()
			for range b.N {
				var result *Result
				var err error
				if scoped {
					result, err = Inspect(context.Background(), Options{Root: root}, []string{app, cache, pref}, 0, nil)
				} else {
					result, err = Scan(context.Background(), Options{Root: root}, 0, nil)
				}
				if err != nil {
					b.Fatal(err)
				}
				want := uint64(2049)
				if scoped {
					want = 49
				}
				if result.Files != want {
					b.Fatalf("fixture count: got%d want%d", result.Files, want)
				}
				b.ReportMetric(float64(result.Dirs), "dirs/op")
				b.ReportMetric(float64(result.Files), "files/op")
			}
		})
	}
}
