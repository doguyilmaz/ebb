package app

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestBoundDuplicatesKeepTheSavedResultWhenTheRootChanges(t *testing.T) {
	a, root := testApp(t)
	ctx := context.Background()
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{"one.bin", "two.bin"} {
		write(t, filepath.Join(root, "docs", name), 2<<20)
	}
	identity, err := walk.CaptureScanRootIdentity(ctx, root)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Scan(ctx, ScanOptions{Root: root, ExpectedRootIdentity: identity, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	before, err := a.FindDuplicates(ctx, root, 1<<20, nil)
	if err != nil || len(before.Groups) != 1 {
		t.Fatalf("bound baseline: %+v %v", before, err)
	}
	saved, err := os.ReadFile(a.statePath("duplicates.json"))
	if err != nil {
		t.Fatal(err)
	}
	var swapped bool
	var swapErr error
	_, err = a.FindDuplicates(ctx, root, 1<<20, func(progress dupes.Progress) {
		if progress.Phase == "sample" && progress.Done == progress.Total {
			swapped = true
			swapErr = os.Rename(root, root+".original")
			if swapErr == nil {
				swapErr = os.MkdirAll(filepath.Join(root, "docs"), 0o700)
			}
		}
	})
	if !swapped || swapErr != nil || !errors.Is(err, walk.ErrScanRootChanged) {
		t.Fatalf("replacement during search: swapped=%t, setup=%v, result=%v", swapped, swapErr, err)
	}
	if err := a.StartDuplicatesForFile(root, filepath.Join(root, "docs", "one.bin"), nil, nil); !errors.Is(err, walk.ErrScanRootChanged) {
		t.Fatalf("reference search accepted a changed root: %v", err)
	}
	after, err := os.ReadFile(a.statePath("duplicates.json"))
	if err != nil || !bytes.Equal(after, saved) {
		t.Fatalf("previous result changed: %v", err)
	}
	result := a.Duplicates().Result
	if result == nil || !result.Time.Equal(before.Time) {
		t.Fatalf("previous result was retired: %+v", result)
	}
}
