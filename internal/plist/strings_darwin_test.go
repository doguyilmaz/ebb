//go:build darwin && cgo

package plist

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"reflect"
	"syscall"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestNativeStringsPreservesBinaryPlistStringSemantics(t *testing.T) {
	keys := []string{"CFBundleIdentifier", "CFBundleName", "CFBundleShortVersionString", "Nested", "Date", "Data", "Number", "Array", "Missing"}
	data, err := os.ReadFile("testdata/mixed.plist")
	if err != nil {
		t.Fatal(err)
	}
	got, err := nativeStringsData(data, keys)
	if err != nil {
		t.Fatal(err)
	}
	want := map[string]string{"CFBundleIdentifier": "com.example.Native", "CFBundleName": "Native & Café 東京", "CFBundleShortVersionString": "1.2.0"}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("native values: %v", got)
	}
	fromBytes, err := StringsData(context.Background(), data, keys...)
	if err != nil || !reflect.DeepEqual(fromBytes, want) {
		t.Fatalf("owned binary bytes: %v %v", fromBytes, err)
	}
	xml, err := sys.Real().Run(context.Background(), "", "plutil", "-convert", "xml1", "-o", "-", "testdata/mixed.plist")
	if err != nil {
		t.Fatal(err)
	}
	legacy, err := topStrings(xml, keys)
	if err != nil || !reflect.DeepEqual(got, legacy) {
		t.Fatalf("native/portable mismatch: %v %v %v", got, legacy, err)
	}
	empty, err := nativeStringsData(data, nil)
	if err != nil || len(empty) != 0 {
		t.Fatalf("empty key selection: %v %v", empty, err)
	}
	for _, invalid := range [][]byte{nil, []byte("invalid"), []byte("<plist><array/></plist>")} {
		if _, err := nativeStringsData(invalid, keys); err == nil {
			t.Fatal("invalid dictionary accepted")
		}
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, handled, err := nativeStringsFile(ctx, "testdata/mixed.plist", keys); !handled || err != context.Canceled {
		t.Fatalf("cancellation: %v %v", handled, err)
	}
}

func TestStringsDataMatchesPlutil(t *testing.T) {
	ctx := context.Background()
	dir := filepath.Join(t.TempDir(), "Proje Çalışma 東京")
	if err := os.Mkdir(dir, 0700); err != nil {
		t.Fatal(err)
	}
	workspace := "/Users/ö/Développer/東京 App/App.xcodeproj"
	doc := func(extra string) string {
		return `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>` + extra + `
	<key>WorkspacePath</key>
	<string>` + workspace + `</string>
</dict>
</plist>`
	}
	files := map[string]string{
		"plain.plist": doc(""),
		"dated.plist": doc("\n\t<key>LastAccessedDate</key>\n\t<date>2026-11-20T05:19:34Z</date>"),
	}
	for name, body := range files {
		if err := os.WriteFile(filepath.Join(dir, name), []byte(body), 0600); err != nil {
			t.Fatal(err)
		}
		if _, err := sys.Real().Run(ctx, "", "plutil", "-convert", "binary1", "-o", filepath.Join(dir, "binary-"+name), filepath.Join(dir, name)); err != nil {
			t.Fatal(err)
		}
	}
	keys := []string{"WorkspacePath"}
	want := map[string]string{"WorkspacePath": workspace}
	for _, name := range []string{"plain.plist", "dated.plist", "binary-plain.plist", "binary-dated.plist"} {
		path := filepath.Join(dir, name)
		data, err := os.ReadFile(path)
		if err != nil {
			t.Fatal(err)
		}
		got, err := StringsData(ctx, data, keys...)
		if err != nil || !reflect.DeepEqual(got, want) {
			t.Fatalf("%s: in-process %v %v", name, got, err)
		}
		xml, err := sys.Real().Run(ctx, "", "plutil", "-convert", "xml1", "-o", "-", path)
		if err != nil {
			t.Fatal(err)
		}
		if legacy, err := topStrings(xml, keys); err != nil || !reflect.DeepEqual(got, legacy) {
			t.Fatalf("%s: plutil xml1 %v %v", name, legacy, err)
		}
	}
	for name, body := range map[string]string{"text.plist": "not a property list", "truncated.plist": doc("")[:120], "array.plist": "<plist><array/></plist>"} {
		path := filepath.Join(dir, name)
		if err := os.WriteFile(path, []byte(body), 0600); err != nil {
			t.Fatal(err)
		}
		var decoded struct{ WorkspacePath string }
		if _, err := StringsData(ctx, []byte(body), keys...); err == nil || DecodeFile(ctx, sys.Real(), path, &decoded) == nil {
			t.Fatalf("%s: malformed property list accepted", name)
		}
	}
}

func TestNativeStringsRejectsSpecialFileWithoutWriter(t *testing.T) {
	if path := os.Getenv("EBB_PLIST_FIFO_CHILD"); path != "" {
		if _, handled, err := nativeStringsFile(context.Background(), path, []string{"Name"}); !handled || err == nil {
			t.Fatalf("special file accepted: %v %v", handled, err)
		}
		return
	}
	root := t.TempDir()
	path := filepath.Join(root, "Info.plist")
	if err := syscall.Mkfifo(path, 0600); err != nil {
		t.Fatal(err)
	}
	exe, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, exe, "-test.run=^TestNativeStringsRejectsSpecialFileWithoutWriter$")
	cmd.Env = []string{"PATH=/usr/bin:/bin", "TMPDIR=" + root, "EBB_PLIST_FIFO_CHILD=" + path}
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("FIFO reader did not reject promptly (child reaped): %v %s", err, out)
	}
}

func TestNativePlistComparison(t *testing.T) {
	if os.Getenv("EBB_NATIVE_BENCH_ROOT") == "" {
		t.Skip("opt-in benchmark")
	}
	dir := t.TempDir()
	data, err := os.ReadFile("testdata/mixed.plist")
	if err != nil {
		t.Fatal(err)
	}
	var paths []string
	for i := range 64 {
		path := filepath.Join(dir, fmt.Sprintf("Info-%d.plist", i))
		if err := os.WriteFile(path, data, 0600); err != nil {
			t.Fatal(err)
		}
		paths = append(paths, path)
	}
	keys := []string{"CFBundleIdentifier", "CFBundleName", "CFBundleDisplayName", "CFBundleShortVersionString", "CFBundleExecutable"}
	expected, err := nativeStringsData(data, keys)
	if err != nil {
		t.Fatal(err)
	}
	for _, kind := range []string{"plutil-process", "foundation-in-process"} {
		samples := []float64{}
		for repeat := 0; repeat < 8; repeat++ {
			start := time.Now()
			for _, path := range paths {
				var got map[string]string
				if kind == "plutil-process" {
					xml, e := sys.Real().Run(context.Background(), "", "plutil", "-convert", "xml1", "-o", "-", path)
					err = e
					if err == nil {
						got, err = topStrings(xml, keys)
					}
				} else {
					got, _, err = nativeStringsFile(context.Background(), path, keys)
				}
				if err != nil || !reflect.DeepEqual(got, expected) {
					t.Fatalf("metadata mismatch %v %v", got, err)
				}
			}
			if repeat > 0 {
				samples = append(samples, float64(time.Since(start))/float64(time.Millisecond))
			}
		}
		result, _ := json.Marshal(map[string]any{"kind": kind, "files": len(paths), "milliseconds": samples})
		fmt.Println(string(result))
	}
}

func TestDictionaryJSONPreservesVolumeCapacityAndNestedRoles(t *testing.T) {
	env := &sys.Fake{RunFn: func(string, string, ...string) ([]byte, error) {
		t.Fatal("native dictionary conversion launched a tool")
		return nil, sys.ErrSandbox
	}}
	data := []byte(`<plist version="1.0"><dict>
	<key>Capacity</key><integer>9007199254740993</integer>
	<key>Volumes</key><array><dict><key>Roles</key><array><string>Data</string></array></dict></array>
	</dict></plist>`)
	var result struct {
		Capacity uint64
		Volumes  []struct{ Roles []string }
	}
	raw, err := DictionaryJSON(t.Context(), env, data)
	if err != nil {
		t.Fatal(err)
	}
	if err := json.Unmarshal(raw, &result); err != nil || result.Capacity != 9007199254740993 ||
		len(result.Volumes) != 1 || !reflect.DeepEqual(result.Volumes[0].Roles, []string{"Data"}) {
		t.Fatalf("incorrect dictionary: %+v, error: %v", result, err)
	}
	if nativeDictionaryJSON([]byte(`<plist version="1.0"><dict><key>Blob</key><data>AQ==</data></dict></plist>`)) != nil {
		t.Fatal("accepted unsupported JSON data")
	}
}
