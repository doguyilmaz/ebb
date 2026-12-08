package app

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/sys"
)

func BenchmarkWideDirectory(b *testing.B) {
	for _, fixture := range []struct {
		name    string
		folders int
		files   int
	}{
		{"stored", 12000, 1200},
		{"mixed", 3500, 7000},
		{"folded", 0, 12000},
	} {
		b.Run(fixture.name, func(b *testing.B) {
			home := b.TempDir()
			env := &sys.Fake{HomeDir: home, GOOS: "darwin",
				Envs:  map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"},
				RunFn: func(string, string, ...string) ([]byte, error) { return nil, sys.ErrSandbox }}
			a, err := New(env)
			if err != nil {
				b.Fatal(err)
			}
			b.Cleanup(func() { <-a.BeginShutdown() })
			root := filepath.Join(home, "local")
			dir := filepath.Join(root, "Studio Projects", "Deliverables", "Archive 2025", "Library", "Workbench")
			if err := os.MkdirAll(dir, 0700); err != nil {
				b.Fatal(err)
			}
			prefixes := []string{"harbor-scene", "HARBOR-RENDER", "東京-Édition", "İstanbul-Kelvin"}
			for i := range fixture.folders {
				name := fmt.Sprintf("%s-%06d", prefixes[i%len(prefixes)], i)
				if err := os.Mkdir(filepath.Join(dir, name), 0700); err != nil {
					b.Fatal(err)
				}
			}
			for i := range fixture.files {
				path := filepath.Join(dir, fmt.Sprintf("%s-%06d.txt", prefixes[i%len(prefixes)], i))
				if err := os.WriteFile(path, []byte("owned bench sample"), 0600); err != nil {
					b.Fatal(err)
				}
			}
			ctx := context.Background()
			if _, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil); err != nil {
				b.Fatal(err)
			}
			for _, test := range []struct {
				name, query string
				limit       int
			}{
				{"top120", "", 120}, {"many5000", "", 5000},
				{"matches", "harbor", 120}, {"miss", "no matches", 120},
			} {
				b.Run(test.name, func(b *testing.B) {
					b.ReportAllocs()
					for b.Loop() {
						got, err := a.Directory(ctx, dir, test.query, test.limit)
						if err != nil || got.Total != fixture.folders+fixture.files {
							b.Fatalf("wide directory returned %d: %v", got.Total, err)
						}
					}
				})
			}
		})
	}
}
