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
