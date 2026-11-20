package detect

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func runner(t *testing.T, outputs map[string]string) func(dir, name string, args ...string) ([]byte, error) {
	return func(dir, name string, args ...string) ([]byte, error) {
		key := name + " " + strings.Join(args, " ")
		for k, v := range outputs {
			if strings.HasPrefix(key, k) {
				if strings.HasPrefix(v, "@") {
					return os.ReadFile(v[1:])
				}
				return []byte(v), nil
			}
		}
		return nil, errors.New("not found: " + key)
	}
}

func paths(f *finding.Finding) []string {
	var out []string
	for _, t := range f.Targets {
		out = append(out, t.Path)
	}
	slices.Sort(out)
	return out
}

func simContext(t *testing.T) *Context {
	tr := treeAt(t, "/",
		"h/Library/Developer/CoreSimulator/Devices/AAAA/data/x=900",
		"h/Library/Developer/CoreSimulator/Devices/BBBB/data/x=400",
		"h/Library/Developer/CoreSimulator/Devices/CCCC/data/x=300",
		"h/Library/Developer/CoreSimulator/Devices/DDDD/data/x=200",
		"System/Library/AssetsV2/a/26.dmg=8000", "System/Library/AssetsV2/b/18.dmg=8400", "System/Library/AssetsV2/c/17.dmg=6600",
		"System/Library/AssetsV2/d/w10.dmg=3800")
	c := ctxFor(t, tr)
	c.Env.(*sys.Fake).RunFn = runner(t, map[string]string{
		"xcrun simctl list devices -j": "@testdata/simctl-devices.json",
		"xcrun simctl runtime list -j": "@testdata/simctl-runtimes.json",
	})
	return c
}

func TestSimulatorsUnavailableAndUnused(t *testing.T) {
	fs, err := simulators{}.Detect(context.Background(), simContext(t))
	if err != nil {
		t.Fatal(err)
	}
	un := byRule(fs, "simulators.unavailable")
	if un == nil || !slices.Equal(paths(un), []string{"/h/Library/Developer/CoreSimulator/Devices/DDDD"}) || un.Bytes != 200<<20 {
		t.Fatalf("unavailable %+v", un)
	}
	if !slices.Equal(un.Targets[0].Command, []string{"xcrun", "simctl", "delete", "DDDD"}) {
		t.Fatalf("command %v", un.Targets[0].Command)
	}
	old := byRule(fs, "simulators.unused")
	if old == nil || !slices.Equal(paths(old), []string{"/h/Library/Developer/CoreSimulator/Devices/BBBB"}) || old.Safety != finding.Caution {
		t.Fatalf("unused %+v", old)
	}
	if !strings.Contains(strings.Join(old.Evidence, " "), "iPad Air") {
		t.Fatalf("evidence %v", old.Evidence)
	}
}

func TestSimulatorsNeverTargetsBooted(t *testing.T) {
	fs, _ := simulators{}.Detect(context.Background(), simContext(t))
	for _, f := range fs {
		for _, p := range paths(&f) {
			if strings.HasSuffix(p, "AAAA") {
				t.Fatalf("booted simulator offered for deletion in %s", f.RuleID)
			}
		}
	}
}

func TestSimulatorRuntimesOlderOnly(t *testing.T) {
	fs, _ := simulators{}.Detect(context.Background(), simContext(t))
	rt := byRule(fs, "simulators.runtimes")
	if rt == nil || len(rt.Targets) != 1 || rt.Targets[0].Bytes != 7000000000 {
		t.Fatalf("runtimes %+v", rt)
	}
	if !slices.Equal(rt.Targets[0].Command, []string{"xcrun", "simctl", "runtime", "delete", "R170"}) {
		t.Fatalf("command %v", rt.Targets[0].Command)
	}
	if rt.Notes == "" {
		t.Fatal("runtime mount note missing")
	}
}

func derivedInfo(workspace string) string {
	return `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>LastAccessedDate</key>
	<date>2026-10-01T05:19:34Z</date>
	<key>WorkspacePath</key>
	<string>` + workspace + `</string>
</dict>
</plist>`
}

func TestDerivedDataOrphaned(t *testing.T) {
	root := t.TempDir()
	dd := "Library/Developer/Xcode/DerivedData/"
	tr := treeAt(t, root, dd+"App-abc/Build/x=300", dd+"Çalışma-東京-def/Build/x=200", dd+"Bad-ghi/Build/x=150", dd+"ModuleCache.noindex/x=100")
	gone := "/p/Proje Çalışma/東京.xcodeproj"
	for dir, body := range map[string]string{"App-abc": derivedInfo("/p/App.xcodeproj"), "Çalışma-東京-def": derivedInfo(gone), "Bad-ghi": "not a property list"} {
		if err := os.MkdirAll(filepath.Join(root, dd, dir), 0700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(root, dd, dir, "info.plist"), []byte(body), 0600); err != nil {
			t.Fatal(err)
		}
	}
	c := ctxFor(t, tr)
	c.Env.(*sys.Fake).HomeDir = root
	c.Env.(*sys.Fake).RunFn = func(_ string, name string, args ...string) ([]byte, error) {
		t.Errorf("unexpected command %s %v", name, args)
		return nil, errors.New("unexpected command")
	}
	c.Exists = func(p string) bool { return p == "/p/App.xcodeproj" }
	fs, _ := derivedData{}.Detect(context.Background(), c)
	orphan := byRule(fs, "deriveddata.orphaned")
	if orphan == nil || !slices.Equal(paths(orphan), []string{filepath.Join(root, dd, "Çalışma-東京-def")}) {
		t.Fatalf("orphaned %+v", orphan)
	}
	if !slices.Equal(orphan.Evidence, []string{gone + " is gone"}) {
		t.Fatalf("evidence %v", orphan.Evidence)
	}
	rest := byRule(fs, "deriveddata")
	if rest == nil || len(rest.Targets) != 3 {
		t.Fatalf("rest %+v", rest)
	}
}

func TestXcodeKeepsSelectedAndNewest(t *testing.T) {
	tr := treeAt(t, "/", "Applications/Xcode-26.6.0.app/Contents/x=3000", "Applications/Xcode-16.4.app/Contents/x=2500",
		"Applications/Xcode-beta.app/Contents/x=2800", "Users/h/Library/Developer/Xcode/Archives/2026/App.xcarchive/x=500")
	c := ctxFor(t, tr)
	c.Env.(*sys.Fake).HomeDir = "/Users/h"
	c.Env.(*sys.Fake).RunFn = runner(t, map[string]string{
		"xcode-select -p": "/Applications/Xcode-beta.app/Contents/Developer\n",
		"plutil -convert json -o - /Applications/Xcode-26.6.0.app/Contents/Info.plist": `{"CFBundleIdentifier":"com.apple.dt.Xcode","CFBundleShortVersionString":"26.6"}`,
		"plutil -convert json -o - /Applications/Xcode-16.4.app/Contents/Info.plist":   `{"CFBundleIdentifier":"com.apple.dt.Xcode","CFBundleShortVersionString":"16.4"}`,
		"plutil -convert json -o - /Applications/Xcode-beta.app/Contents/Info.plist":   `{"CFBundleIdentifier":"com.apple.dt.Xcode","CFBundleShortVersionString":"26.1"}`,
	})
	fs, _ := xcode{}.Detect(context.Background(), c)
	old := byRule(fs, "xcode.old")
	if old == nil || !slices.Equal(paths(old), []string{"/Applications/Xcode-16.4.app"}) || old.Safety != finding.Caution {
		t.Fatalf("old xcodes %+v", old)
	}
	arch := byRule(fs, "xcode.archives")
	if arch == nil || arch.Targets[0].Path != "/Users/h/Library/Developer/Xcode/Archives" || !strings.Contains(arch.Evidence[0], "1 archive") {
		t.Fatalf("archives %+v", arch)
	}
}

func TestAndroidUnusedAvdsAndUnreferencedImages(t *testing.T) {
	tr := home(t,
		".android/avd/Pixel_7.avd/userdata.img=900@1735689600",
		".android/avd/Pixel_9.avd/userdata.img=800@1792000000",
		"Library/Android/sdk/system-images/android-34/google_apis/arm64-v8a/system.img=1500",
		"Library/Android/sdk/system-images/android-33/google_apis/arm64-v8a/system.img=1400")
	c := ctxFor(t, tr)
	c.ReadFile = func(p string) ([]byte, error) {
		switch p {
		case "/h/.android/avd/Pixel_7.avd/config.ini":
			return []byte("hw.cpu.arch=arm64\nimage.sysdir.1=system-images/android-34/google_apis/arm64-v8a/\n"), nil
		case "/h/.android/avd/Pixel_9.avd/config.ini":
			return []byte("image.sysdir.1 = system-images/android-34/google_apis/arm64-v8a/\n"), nil
		}
		return nil, os.ErrNotExist
	}
	fs, _ := android{}.Detect(context.Background(), c)
	avd := byRule(fs, "android.avds")
	if avd == nil || !slices.Equal(paths(avd), []string{"/h/.android/avd/Pixel_7.avd", "/h/.android/avd/Pixel_7.ini"}) {
		t.Fatalf("avds %+v", avd)
	}
	img := byRule(fs, "android.images")
	if img == nil || !slices.Equal(paths(img), []string{"/h/Library/Android/sdk/system-images/android-33/google_apis/arm64-v8a"}) {
		t.Fatalf("images %+v", img)
	}
}

type simctlEnv struct {
	*sys.Fake
	before func(ctx context.Context, args []string) error
}

func (e simctlEnv) Run(ctx context.Context, dir, name string, args ...string) ([]byte, error) {
	if err := e.before(ctx, args); err != nil {
		return nil, err
	}
	return e.Fake.Run(ctx, dir, name, args...)
}

func TestSimulatorsQueryDevicesAndRuntimesTogether(t *testing.T) {
	defer func(d time.Duration) { simctlTimeout = d }(simctlTimeout)
	simctlTimeout = 2 * time.Second
	c := simContext(t)
	arrived := make(chan struct{}, 2)
	c.Env = simctlEnv{c.Env.(*sys.Fake), func(ctx context.Context, _ []string) error {
		arrived <- struct{}{}
		for len(arrived) < 2 {
			select {
			case <-ctx.Done():
				return ctx.Err()
			case <-time.After(time.Millisecond):
			}
		}
		return nil
	}}
	fs, err := simulators{}.Detect(context.Background(), c)
	if err != nil || byRule(fs, "simulators.unavailable") == nil || byRule(fs, "simulators.runtimes") == nil {
		t.Fatalf("both simctl queries must be in flight together: %v %v", fs, err)
	}
}

func TestSimulatorsBoundHungSimctl(t *testing.T) {
	defer func(d time.Duration) { simctlTimeout = d }(simctlTimeout)
	simctlTimeout = 50 * time.Millisecond
	for name, hung := range map[string]string{"devices": "devices", "runtimes": "runtime", "both": "simctl"} {
		t.Run(name, func(t *testing.T) {
			c := simContext(t)
			c.Env = simctlEnv{c.Env.(*sys.Fake), func(ctx context.Context, args []string) error {
				if hung == "simctl" || slices.Contains(args, hung) {
					<-ctx.Done()
					return ctx.Err()
				}
				return nil
			}}
			start := time.Now()
			fs, err := simulators{}.Detect(context.Background(), c)
			if elapsed := time.Since(start); elapsed > 5*time.Second {
				t.Fatalf("hung simctl stalled detection for %v", elapsed)
			}
			if err != nil {
				t.Fatal(err)
			}
			if hung == "runtime" {
				if byRule(fs, "simulators.unavailable") == nil || byRule(fs, "simulators.runtimes") != nil {
					t.Fatalf("a hung runtime list must only drop runtime findings: %+v", fs)
				}
				return
			}
			if len(fs) != 0 {
				t.Fatalf("a hung device list must yield nothing: %+v", fs)
			}
		})
	}
}

func TestDetectorsSkipWhenToolMissing(t *testing.T) {
	c := simContext(t)
	c.Env.(*sys.Fake).RunFn = func(string, string, ...string) ([]byte, error) { return nil, sys.ErrSandbox }
	fs, err := simulators{}.Detect(context.Background(), c)
	if err != nil || len(fs) != 0 {
		t.Fatalf("missing simctl must yield nothing: %v %v", fs, err)
	}
}

func TestXcodeIgnoresOtherAppsNamedLikeXcode(t *testing.T) {
	tr := treeAt(t, "/", "Applications/Xcode-26.6.0.app/Contents/x=3000", "Applications/Xcodes.app/Contents/x=50", "Applications/Xcode-16.4.app/Contents/x=2500")
	c := ctxFor(t, tr)
	c.Env.(*sys.Fake).RunFn = runner(t, map[string]string{
		"xcode-select -p": "/Applications/Xcode-26.6.0.app/Contents/Developer\n",
		"plutil -convert json -o - /Applications/Xcode-26.6.0.app/Contents/Info.plist": `{"CFBundleIdentifier":"com.apple.dt.Xcode","CFBundleShortVersionString":"26.6"}`,
		"plutil -convert json -o - /Applications/Xcode-16.4.app/Contents/Info.plist":   `{"CFBundleIdentifier":"com.apple.dt.Xcode","CFBundleShortVersionString":"16.4"}`,
		"plutil -convert json -o - /Applications/Xcodes.app/Contents/Info.plist":       `{"CFBundleIdentifier":"com.xcodesorg.xcodesapp","CFBundleShortVersionString":"4.1.1"}`,
	})
	fs, _ := xcode{}.Detect(context.Background(), c)
	old := byRule(fs, "xcode.old")
	if old == nil || !slices.Equal(paths(old), []string{"/Applications/Xcode-16.4.app"}) {
		t.Fatalf("only real Xcode apps may be offered: %+v", old)
	}
}

func TestSimulatorsSkipDevicesOutsideScan(t *testing.T) {
	tr := home(t, "Library/Developer/CoreSimulator/Devices/BBBB/data/x=400")
	c := ctxFor(t, tr)
	c.Env.(*sys.Fake).RunFn = runner(t, map[string]string{
		"xcrun simctl list devices -j": "@testdata/simctl-devices.json",
		"xcrun simctl runtime list -j": "@testdata/simctl-runtimes.json",
	})
	fs, _ := simulators{}.Detect(context.Background(), c)
	if un := byRule(fs, "simulators.unavailable"); un != nil {
		t.Fatalf("devices not in the scanned tree must not be offered: %+v", un)
	}
	if rt := byRule(fs, "simulators.runtimes"); rt != nil {
		t.Fatalf("runtime images outside the scan must not count: %+v", rt)
	}
}

func TestSimulatorsSkipWithoutCoreSimulator(t *testing.T) {
	c := ctxFor(t, home(t, "Documents/x=1"))
	c.Env.(*sys.Fake).RunFn = func(string, string, ...string) ([]byte, error) {
		t.Fatal("xcrun must not run on a Mac without simulators (it would offer to install developer tools)")
		return nil, nil
	}
	simulators{}.Detect(context.Background(), c)
}

func TestExistsOnlyReportsMissingWhenCertain(t *testing.T) {
	dir := t.TempDir()
	locked := filepath.Join(dir, "locked")
	if err := os.Mkdir(locked, 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.Chmod(locked, 0); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { os.Chmod(locked, 0o700) })
	if err := os.Symlink("/Volumes/ebb-not-mounted/Projects", filepath.Join(dir, "away")); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(".", filepath.Join(dir, "here")); err != nil {
		t.Fatal(err)
	}
	c := &Context{}
	for p, want := range map[string]bool{
		dir:                                          true,
		filepath.Join(dir, "gone.xcodeproj"):         false,
		filepath.Join(locked, "App.xcodeproj"):       true,
		"/Volumes/ebb-not-mounted/App.xcodeproj":     true,
		filepath.Join(dir, "away", "App.xcodeproj"):  true,
		filepath.Join(dir, "here", "gone.xcodeproj"): false,
	} {
		if os.Geteuid() == 0 && strings.HasPrefix(p, locked) {
			continue
		}
		if got := c.exists(p); got != want {
			t.Errorf("exists(%q) = %v, want %v", p, got, want)
		}
	}
}
