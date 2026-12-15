package app

import (
	"context"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestScanPreviewOnlyNavigatesCurrentWalk(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	a := &App{workEpoch: 42}
	if a.ScanPreview(ctx, 0, 0, "").Folder != nil {
		t.Fatal("idle preview")
	}
	tr := tree.New("/fixture")
	var child tree.ID
	tr.Write(func(w *tree.Writer) { child = w.AddDir(0, []byte("branch"), 0, 0); w.AddSmall(child, 1, 42, 42, 42, 0) })
	a.liveWalk = &liveWalk{ctx, tr}
	got := a.ScanPreview(ctx, 0, 0, "")
	if got.Epoch != 42 || got.Folder == nil || got.Folder.Folders[0].Name != "branch" {
		t.Fatal(got)
	}
	if a.ScanPreview(ctx, 0, child, "").Folder != nil || a.ScanPreview(ctx, 41, child, "").Folder != nil {
		t.Fatal("stale ID accepted")
	}
	if a.ScanPreview(ctx, 42, child, "").Folder.Bytes != 42 {
		t.Fatal("missing live totals")
	}
	cancel()
	if a.ScanPreview(context.Background(), 42, child, "").Folder != nil {
		t.Fatal("canceled data remained visible")
	}
}
