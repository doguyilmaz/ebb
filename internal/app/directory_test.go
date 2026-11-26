package app

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"
)

func TestChildrenReportsAnUnavailableLiveFolderAndKeepsTheSavedChildren(t *testing.T) {
	a, root := testApp(t)
	t.Cleanup(func() { <-a.BeginShutdown() })
	ctx := context.Background()
	folder := filepath.Join(root, "Current")
	write(t, filepath.Join(folder, "recorded.bin"), 2<<20)
	write(t, filepath.Join(folder, "small.txt"), 128)
	saved, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
	if err != nil || saved.Meta.RootIdentity != "" {
		t.Fatalf("expected an unbound fixture: %v", err)
	}
	children, err := a.ChildrenContext(ctx, folder, 10, true)
	if err != nil || len(children.Items) != 1 || len(children.Small) != 1 || children.Small[0].Name != "small.txt" {
		t.Fatalf("live children: %+v, %v", children, err)
	}
	if err := os.Rename(folder, filepath.Join(root, "Offline fixture")); err != nil {
		t.Fatal(err)
	}
	if _, err := a.ChildrenContext(ctx, folder, 10, true); !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("unavailable live folder: %v", err)
	}
	current, err := a.Last()
	if err != nil || current.Meta.ID != saved.Meta.ID {
		t.Fatalf("saved scan changed after a failed read: %v", err)
	}
	recorded, err := a.ChildrenContext(ctx, folder, 10, false)
	if err != nil || len(recorded.Items) != 1 || recorded.Items[0].Name != "recorded.bin" || len(recorded.Small) != 0 {
		t.Fatalf("saved children: %+v, %v", recorded, err)
	}
}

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
