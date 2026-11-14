package app

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
)

func TestIncrementalScanAfterABurstMatchesFullEnumeration(t *testing.T) {
	a, root := testApp(t)
	for dir := range 120 {
		folder := filepath.Join(root, "burst", fmt.Sprintf("folder-%03d", dir))
		if err := os.MkdirAll(folder, 0700); err != nil {
			t.Fatal(err)
		}
		for file := range 20 {
			if err := os.WriteFile(filepath.Join(folder, fmt.Sprintf("file-%02d", file)), []byte("old"), 0600); err != nil {
				t.Fatal(err)
			}
		}
	}
	if _, err := a.Scan(context.Background(), ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	// Only file contents change here; directory timestamps cannot reveal this.
	for dir := range 120 {
		for file := range 20 {
			path := filepath.Join(root, "burst", fmt.Sprintf("folder-%03d/file-%02d", dir, file))
			if err := os.WriteFile(path, make([]byte, 8192+file*1024), 0600); err != nil {
				t.Fatal(err)
			}
		}
	}
	again, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil)
	if err != nil || !again.Meta.Incremental {
		t.Fatalf("burst incremental scan: %+v %v", again, err)
	}
	full, err := a.Scan(context.Background(), ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	got, want := again.Tree.Node(again.Tree.Root()), full.Tree.Node(full.Tree.Root())
	if got.Alloc != want.Alloc || got.Unique != want.Unique || got.Files != want.Files || got.Logical != want.Logical {
		t.Fatalf("burst incremental=%+v full=%+v", got, want)
	}
}
