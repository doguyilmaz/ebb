package apps

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// A whole warm inventory request, including directory enumeration, native
// metadata checks, matching and sorting. Fixtures contain no user data and are
// removed by the benchmark runner; empty preference files keep disk use small.
func BenchmarkInstalledAppsLargePreferenceDirectory(b *testing.B) {
	if runtime.GOOS != "darwin" {
		b.Skip("native macOS metadata benchmark")
	}
	home := b.TempDir()
	prefs := filepath.Join(home, "Library", "Preferences")
	if err := os.MkdirAll(prefs, 0o755); err != nil {
		b.Fatal(err)
	}
	const appCount, preferenceCount = 250, 10_000
	for i := range appCount {
		name := fmt.Sprintf("App%05d", i)
		contents := filepath.Join(home, "Applications", name+".app", "Contents")
		if err := os.MkdirAll(contents, 0o755); err != nil {
			b.Fatal(err)
		}
		doc := fmt.Sprintf(`<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.example.%s</string><key>CFBundleName</key><string>%s</string><key>CFBundleShortVersionString</key><string>1.0.0</string><key>CFBundleExecutable</key><string>Helper</string></dict></plist>`, name, name)
		if err := os.WriteFile(filepath.Join(contents, "Info.plist"), []byte(doc), 0o644); err != nil {
			b.Fatal(err)
		}
	}
	for i := range preferenceCount {
		if err := os.WriteFile(filepath.Join(prefs, fmt.Sprintf("COM.Example.App%05d.helper.plist", i)), nil, 0o644); err != nil {
			b.Fatal(err)
		}
	}
	scan, err := walk.Scan(context.Background(), walk.Options{Root: home}, time.Minute, nil)
	if err != nil {
		b.Fatal(err)
	}
	env := &sys.Fake{HomeDir: home, GOOS: "darwin", Envs: map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"},
		RunFn: func(_ string, name string, args ...string) ([]byte, error) {
			if name == "plutil" {
				return exec.Command(name, args...).Output()
			}
			return nil, sys.ErrSandbox
		}}
	source := Source{Env: env, Tree: scan.Tree}
	if apps, complete := source.Installed(context.Background()); !complete || len(apps) != appCount {
		b.Fatalf("fixture inventory: complete=%v count=%d", complete, len(apps))
	}
	b.ReportAllocs()
	b.ResetTimer()
	for range b.N {
		if apps, complete := source.Installed(context.Background()); !complete || len(apps) != appCount {
			b.Fatalf("inventory: complete=%v count=%d", complete, len(apps))
		}
	}
	b.ReportMetric(appCount, "apps/op")
	b.ReportMetric(preferenceCount, "preferences/op")
}
