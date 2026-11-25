package app

import (
	"context"
	"os"
	"path/filepath"
	"testing"
)

func TestDirectoryRanksStoredAndLiveRowsAndKeepsTheirEvidence(t *testing.T) {
	a, root := testApp(t)
	t.Cleanup(func() { <-a.BeginShutdown() })
	ctx := context.Background()
	dir := filepath.Join(root, "Studio Archive", "Deliveries")
	protected := filepath.Join(dir, "Harbor Sealed")
	withdrawn := filepath.Join(dir, "Harbor Withdrawn")
	for _, path := range []string{protected, withdrawn} {
		if err := os.MkdirAll(path, 0700); err != nil {
			t.Fatal(err)
		}
	}
	draft := filepath.Join(dir, "Harbor Draft.txt")
	source := filepath.Join(dir, "Harbor Source.txt")
	linked := filepath.Join(dir, "Harbor Linked.txt")
	write(t, draft, 128)
	write(t, source, 129)
	if err := os.Link(source, linked); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	settings := a.Settings()
	withRule := settings
	withRule.Protect = []string{protected}
	if _, err := a.SaveSettingsIfCurrent(settings, withRule); err != nil {
		t.Fatal(err)
	}
	if err := a.SetNote("path:"+protected, "Retain the approved delivery"); err != nil {
		t.Fatal(err)
	}
	if err := os.Remove(withdrawn); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(filepath.Join(dir, "Harbor New"), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(filepath.Base(source), filepath.Join(dir, "Harbor Alias")); err != nil {
		t.Fatal(err)
	}
	write(t, filepath.Join(dir, "Harbor Large.bin"), 2<<20)

	list, err := a.Directory(ctx, dir, "HARBOR", 2)
	if err != nil || list.Path != dir || list.Total != 5 || list.Matched != 5 || list.Changed != 3 || list.Unreadable != 0 || !list.Truncated {
		t.Fatalf("limited listing: %+v, %v", list, err)
	}
	if len(list.Items) != 2 || list.Items[0].Path != draft || list.Items[1].Path != linked || list.Items[1].Bytes != 0 {
		t.Fatalf("ranked live rows: %+v", list.Items)
	}
	kept, err := a.Directory(ctx, dir, "HARBOR SEALED", 1)
	if err != nil || kept.Total != 5 || kept.Matched != 1 || kept.Changed != 3 || kept.Truncated || len(kept.Items) != 1 {
		t.Fatalf("filtered listing: %+v, %v", kept, err)
	}
	if got := kept.Items[0]; got.Path != protected || got.RuleProtection != "rule" || got.Note != "Retain the approved delivery" {
		t.Fatalf("stored evidence: %+v", got)
	}
	retired, err := a.Directory(ctx, dir, "withdrawn", 1)
	if err != nil || len(retired.Items) != 1 || retired.Items[0].Path != withdrawn {
		t.Fatalf("saved row must remain readable: %+v, %v", retired, err)
	}
}
