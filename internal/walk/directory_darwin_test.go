package walk

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"syscall"
	"testing"
)

type directoryFlagInfo struct {
	os.FileInfo
	stat syscall.Stat_t
}

func (i directoryFlagInfo) Sys() any { return &i.stat }

func TestNativeOnlineOnlyIsIndependentOfAllocatedSize(t *testing.T) {
	path := filepath.Join(t.TempDir(), "Empty but local.txt")
	if err := os.WriteFile(path, nil, 0600); err != nil {
		t.Fatal(err)
	}
	info, err := os.Lstat(path)
	if err != nil {
		t.Fatal(err)
	}
	if IsOnlineOnly(info) || ObserveOnlineOnly(t.Context(), path) {
		t.Fatal("a local empty file was mistaken for a placeholder")
	}
	stamp := *info.Sys().(*syscall.Stat_t)
	stamp.Flags |= sfDataless
	if !IsOnlineOnly(directoryFlagInfo{FileInfo: info, stat: stamp}) {
		t.Fatal("the native placeholder flag was lost")
	}
	if got := (DirectoryEntry{OnlineOnly: true, Alloc: 4096, Nlink: 1}).Reclaimable(); got != 0 {
		t.Fatalf("placeholder contributed %d bytes of reclaimable data", got)
	}
}

func TestDarwinDirectoryKeepsItsPlaceWhenTheSizeHintIsTooSmall(t *testing.T) {
	root := t.TempDir()
	want := make(map[string]struct{}, 1024)
	for i := range 1024 {
		name := fmt.Sprintf("deliverable-%04d.txt", i)
		if err := os.WriteFile(filepath.Join(root, name), nil, 0600); err != nil {
			t.Fatal(err)
		}
		want[name] = struct{}{}
	}
	directory, err := os.Open(root)
	if err != nil {
		t.Fatal(err)
	}
	defer directory.Close()

	if err := readDirectoryEntries(context.Background(), directory, 64, func(entry DirectoryEntry) error {
		if entry.Err != nil {
			return entry.Err
		}
		if _, ok := want[entry.Name]; !ok {
			return fmt.Errorf("unexpected or duplicate entry %q", entry.Name)
		}
		delete(want, entry.Name)
		return nil
	}); err != nil {
		t.Fatal(err)
	}
	if len(want) != 0 {
		t.Fatalf("missed %d entries after growing the buffer", len(want))
	}
}
