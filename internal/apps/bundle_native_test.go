//go:build darwin && cgo

package apps

import (
	"context"
	"os"
	"path/filepath"
	"syscall"
	"testing"
)

func TestBundleReadsOwnedBinaryMetadataAndRejectsFIFO(t *testing.T) {
	path := catalogueBundle(t, t.TempDir(), "Binary.app", "placeholder")
	info := filepath.Join(path, "Contents", "Info.plist")
	data, err := os.ReadFile("../plist/testdata/mixed.plist")
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(info, data, 0600); err != nil {
		t.Fatal(err)
	}
	b, err := ReadBundle(context.Background(), path)
	if err != nil || b.BundleID != "com.example.Native" || b.Name != "Native & Café 東京" || b.Version != "1.2.0" {
		t.Fatalf("binary bundle metadata: %+v %v", b, err)
	}
	if err := os.Remove(info); err != nil {
		t.Fatal(err)
	}
	if err := syscall.Mkfifo(info, 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := ReadBundle(context.Background(), path); err == nil {
		t.Fatal("named pipe became bundle metadata")
	}
}
