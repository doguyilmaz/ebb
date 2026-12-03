package app

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestChildrenReportsAnUnavailableLiveFolderAndKeepsTheSavedChildren(t *testing.T) {
	a, root := testApp(t)
	t.Cleanup(func() { <-a.BeginShutdown() })
	ctx := context.Background()
	folder := filepath.Join(root, "Current")
	write(t, filepath.Join(folder, "recorded.bin"), 2<<20)
	write(t, filepath.Join(folder, "also-recorded.bin"), 1<<20)
	write(t, filepath.Join(folder, "small.txt"), 128)
	saved, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
	if err != nil || saved.Meta.RootIdentity != "" {
		t.Fatalf("expected an unbound fixture: %v", err)
	}
	// The second recorded file falls outside the row limit. It still must
	// be excluded from the live list of folded files.
	children, err := a.ChildrenContext(ctx, folder, 1, true)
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
	recorded, err := a.ChildrenContext(ctx, folder, 1, false)
	if err != nil || len(recorded.Items) != 1 || recorded.Items[0].Name != "recorded.bin" || len(recorded.Small) != 0 {
		t.Fatalf("saved children: %+v, %v", recorded, err)
	}
}

func TestDirectoryKeepsOnlineOnlyEvidenceAcrossSavedAndLiveRows(t *testing.T) {
	a, root := testApp(t)
	t.Cleanup(func() { <-a.BeginShutdown() })
	ctx := context.Background()
	root = filepath.Join(root, "Owned fixtures")
	write(t, filepath.Join(root, "Recorded", "Scanned.bin"), 2<<20)
	saved, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	visit := func(_ context.Context, relative string, receive func(walk.DirectoryEntry) error) error {
		if relative != "." {
			t.Fatalf("read a different folder: %s", relative)
		}
		for _, entry := range []walk.DirectoryEntry{
			{Name: "Online file", Kind: tree.KindFile, OnlineOnly: true, Alloc: 2 << 20},
			{Name: "Recorded", Kind: tree.KindDir, OnlineOnly: true},
			{Name: "Online folder", Kind: tree.KindDir, OnlineOnly: true},
			{Name: "Local", Kind: tree.KindFile, Alloc: 4096, Nlink: 1},
			{Name: "New local folder", Kind: tree.KindDir},
			{Name: "Unreadable placeholder", Kind: tree.KindFile, OnlineOnly: true, Err: os.ErrPermission},
		} {
			if err := receive(entry); err != nil {
				return err
			}
		}
		return nil
	}
	for _, limit := range []int{1, 4} {
		result, err := a.directory(ctx, saved, saved.Tree.Root(), "", limit, visit)
		if err != nil || len(result.Items) != limit || result.Truncated != (limit < 4) ||
			result.Total != 4 || result.Changed != 1 || result.Unreadable != 1 {
			t.Fatalf("online-only listing with limit %d: %+v, %v", limit, result, err)
		}
		if result.Items[0].Name != "Local" {
			t.Fatalf("limit %d: recorded sizes of online-only items displaced the local file: %+v", limit, result.Items)
		}
		for _, item := range result.Items {
			switch item.Name {
			case "Recorded":
				if !item.OnlineOnly || item.Alloc == 0 || item.Bytes != 0 || item.Kind != "dir" {
					t.Fatalf("saved row lost its live protection or recorded size: %+v", item)
				}
			case "Online file", "Online folder":
				isFile := item.Name == "Online file"
				if !item.OnlineOnly || item.Alloc != 0 || item.Bytes != 0 || (item.Files == 1) != isFile || (item.Kind == "file") != isFile {
					t.Fatalf("new placeholder implies local contents: %+v", item)
				}
			case "Local":
				if item.OnlineOnly || item.Bytes != 4096 {
					t.Fatalf("local file was incorrectly marked online-only: %+v", item)
				}
			default:
				t.Fatalf("unexpected row: %+v", item)
			}
		}
	}
	result, err := a.directory(ctx, saved, saved.Tree.Root(), "online folder", 1, visit)
	if err != nil || len(result.Items) != 1 || result.Items[0].Name != "Online folder" || !result.Items[0].OnlineOnly {
		t.Fatalf("filtered listing dropped the placeholder: %+v, %v", result, err)
	}
}

func TestDirectoryLimitRetainsLocalRowsEvenWhenTheirAllocationIsZero(t *testing.T) {
	a, root := testApp(t)
	t.Cleanup(func() { <-a.BeginShutdown() })
	ctx := context.Background()
	root = filepath.Join(root, "Availability fixture")
	write(t, filepath.Join(root, "A saved", "large"), 2<<20)
	write(t, filepath.Join(root, "Z local folder", "small"), 1)
	scan, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	entries := []walk.DirectoryEntry{
		{Name: "A saved", Kind: tree.KindDir, OnlineOnly: true},
		{Name: "B new placeholder", Kind: tree.KindFile, OnlineOnly: true},
		{Name: "Y empty local", Kind: tree.KindFile},
		{Name: "Z local folder", Kind: tree.KindDir},
	}
	for range 2 {
		visit := func(_ context.Context, _ string, receive func(walk.DirectoryEntry) error) error {
			for _, entry := range entries {
				if err := receive(entry); err != nil {
					return err
				}
			}
			return nil
		}
		want := []string{"Z local folder", "Y empty local", "A saved", "B new placeholder"}
		for limit := 1; limit <= len(want); limit++ {
			got, err := a.directory(ctx, scan, scan.Tree.Root(), "", limit, visit)
			if err != nil || len(got.Items) != limit || got.Total != 4 || got.Matched != 4 || got.Truncated != (limit < 4) {
				t.Fatalf("limit %d: %+v, %v", limit, got, err)
			}
			for i, row := range got.Items {
				if row.Name != want[i] || row.OnlineOnly != (i >= 2) {
					t.Fatalf("limit %d, row %d: %+v", limit, i, row)
				}
			}
		}
		slices.Reverse(entries)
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

func TestDirectoryRanksDirectFirmlinksByTheirDisplayedPaths(t *testing.T) {
	a, root := testApp(t)
	t.Cleanup(func() { <-a.BeginShutdown() })
	ctx := context.Background()
	data := filepath.Join(root, "Fixture Data")
	for _, name := range []string{"Alpha Local", "Book Alias", "Studio Alias", "Tools Local"} {
		if err := os.MkdirAll(filepath.Join(data, name), 0700); err != nil {
			t.Fatal(err)
		}
	}
	live := []string{"Aardvark Local.txt", "Late Local.txt", "Zürich Local.txt"}
	for _, name := range live {
		write(t, filepath.Join(data, name), 0)
	}
	saved, err := a.Scan(ctx, ScanOptions{Root: data, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	table := filepath.Join(root, "firmlinks")
	if err := os.WriteFile(table, []byte("/Book Alias\tBook Alias\n/Studio Alias\tStudio Alias\n"), 0600); err != nil {
		t.Fatal(err)
	}
	recordedRoot := saved.Tree.RootPath()
	a.Links = volume.LoadFirmlinks(table, recordedRoot)
	var expected []api.Item
	for _, id := range saved.Tree.Children(saved.Tree.Root()) {
		node := saved.Tree.Node(id)
		expected = append(expected, api.Item{Path: a.Links.Display(saved.Tree.Path(id)), Alloc: node.Alloc})
	}
	if len(expected) != 4 {
		t.Fatalf("expected four recorded child folders, got %+v", expected)
	}
	for _, name := range live {
		expected = append(expected, api.Item{Path: filepath.Join(recordedRoot, name)})
	}
	slices.SortFunc(expected, func(a, b api.Item) int {
		if directoryBefore(a, b) {
			return -1
		}
		if directoryBefore(b, a) {
			return 1
		}
		return 0
	})
	for _, limit := range []int{1, 2, 4, len(expected)} {
		got, err := a.Directory(ctx, recordedRoot, "", limit)
		if err != nil || len(got.Items) != limit || got.Total != len(expected) || got.Matched != len(expected) || got.Truncated != (limit < len(expected)) {
			t.Fatalf("directory limit %d: %+v, %v", limit, got, err)
		}
		for index, item := range got.Items {
			if item.Path != expected[index].Path || item.Alloc != expected[index].Alloc {
				t.Fatalf("directory rank %d with limit %d: %+v, want %+v", index, limit, item, expected[index])
			}
		}
	}
}
