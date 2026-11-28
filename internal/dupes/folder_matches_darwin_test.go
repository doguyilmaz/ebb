//go:build darwin

package dupes

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func matchedFolder(t *testing.T) (*FolderInventory, *FolderMatches, []string) {
	t.Helper()
	root := t.TempDir()
	paths := []string{filepath.Join(root, "A/Inner/first.pdf"), filepath.Join(root, "A/Inner/second.pdf")}
	for _, path := range paths {
		write(t, path, content(1, 2<<20))
	}
	inventory, err := InspectFolder(context.Background(), root, nil)
	if err != nil {
		t.Fatal(err)
	}
	matches, err := inventory.Find(context.Background(), 1<<20, "", nil)
	if err != nil || len(matches.Snapshot().Groups) != 1 {
		t.Fatalf("private search: %+v, %v", matches, err)
	}
	return inventory, matches, paths
}

func TestFolderMatchingChecksFullContentAndOwnsItsReport(t *testing.T) {
	root := t.TempDir()
	data := content(2, 2<<20)
	selected := filepath.Join(root, "Documents", "chosen.pdf")
	write(t, selected, data)
	write(t, filepath.Join(root, "Copies", "copy.bin"), data)
	edited := bytes.Clone(data)
	edited[len(edited)/2] ^= 0xff
	write(t, filepath.Join(root, "Documents", "different-middle.pdf"), edited)
	for _, name := range []string{"other-a", "other-b"} {
		write(t, filepath.Join(root, "Others", name), content(7, 2<<20))
	}
	inventory, err := InspectFolder(context.Background(), root, nil)
	if err != nil {
		t.Fatal(err)
	}
	matches, err := inventory.Find(context.Background(), 1<<20, "", nil)
	if err != nil {
		t.Fatal(err)
	}
	report := matches.Snapshot()
	if len(report.Groups) != 2 || report.Verification != OwnedFolderVerification || report.Root != root || report.Skipped != 0 {
		t.Fatalf("exact results: %+v", report)
	}
	for _, group := range report.Groups {
		if len(group.Copies) != 2 {
			t.Fatal("same ends/different middle became a match")
		}
		if err := matches.RevalidateSelection(context.Background(), []string{group.Copies[0].Path}); err != nil {
			t.Fatal(err)
		}
	}
	if matches.RetainedBytes() < inventory.location.RetainedBytes() {
		t.Fatal("result cache cost omitted its provenance")
	}
	keep := report.Groups[0].Copies[0].Path
	report.Groups[0].Copies[0].Path = "/changed-report"
	report.Groups[0].Copies[0].Stamp.Ino = 0
	report.Groups[0].Hash = "changed"
	if fresh := matches.Snapshot(); fresh.Groups[0].Copies[0].Path != keep || fresh.Groups[0].Copies[0].Stamp.Ino == 0 || fresh.Groups[0].Hash == "changed" {
		t.Fatal("display data mutated the private result owner")
	}
	encoded, err := json.Marshal(matches)
	if err != nil {
		t.Fatal(err)
	}
	var decoded FolderMatches
	if err := json.Unmarshal(encoded, &decoded); err != nil {
		t.Fatal(err)
	}
	if decoded.RevalidateSelection(context.Background(), []string{keep}) == nil {
		t.Fatal("serialized result manufactured native proof")
	}
	reference, err := inventory.Find(context.Background(), 100<<20, selected, nil)
	if err != nil {
		t.Fatal(err)
	}
	single := reference.Snapshot()
	if single.ReferencePath != selected || len(single.Groups) != 1 || single.Groups[0].Copies[0].Path != selected || single.MinSize != 1<<20 {
		t.Fatalf("reference scope: %+v", single)
	}
	if _, err := inventory.Find(context.Background(), 1<<20, filepath.Join(filepath.Dir(root), "outside"), nil); !errors.Is(err, ErrReferenceUnavailable) {
		t.Fatalf("foreign reference: %v", err)
	}
}

func TestFolderReferenceRetainsSmallSizePeersAndRejectsAnEditedReference(t *testing.T) {
	ctx, root := context.Background(), t.TempDir()
	data := content(3, 48<<10)
	reference := filepath.Join(root, "Original/photo.png")
	copy := filepath.Join(root, "Exports/photo.png")
	write(t, reference, data)
	write(t, copy, data)
	other := bytes.Clone(data)
	other[len(other)/2] ^= 0xff
	write(t, filepath.Join(root, "Exports/different.png"), other)
	write(t, filepath.Join(root, "Exports/empty.png"), nil)
	for i := range 128 {
		write(t, filepath.Join(root, fmt.Sprintf("Notes/note-%03d.txt", i)), []byte("unrelated small file"))
	}
	inventory, err := InspectFolderForReference(ctx, root, reference, nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	if _, kept := inventory.tree.Lookup(filepath.Join(root, "Notes/note-000.txt")); kept || inventory.Summary().Files != 132 {
		t.Fatal("unrelated small entries should count toward discovery without individual retention")
	}
	matches, err := inventory.Find(ctx, 0, reference, nil)
	if err != nil {
		t.Fatal(err)
	}
	result := matches.Snapshot()
	if result.MinSize != uint64(len(data)) || len(result.Groups) != 1 || len(result.Groups[0].Copies) != 2 ||
		result.Groups[0].Copies[0].Path != reference || result.Groups[0].Copies[1].Path != copy {
		t.Fatalf("wrong exact small-file result: %+v", result)
	}
	if err := matches.RevalidateSelection(ctx, []string{reference}); err != nil {
		t.Fatal(err)
	}
	write(t, reference, other)
	if _, err := inventory.Find(ctx, 0, reference, nil); !errors.Is(err, ErrReferenceUnavailable) {
		t.Fatalf("same-size edit was accepted as the pinned reference: %v", err)
	}
	if _, err := InspectFolderForReference(ctx, root, filepath.Join(root, "Exports/empty.png"), nil, nil); !errors.Is(err, ErrReferenceUnavailable) {
		t.Fatalf("empty reference was accepted: %v", err)
	}
}

func TestFolderSelectionRejectsChangedKeeperExtraAndAmbiguousRequests(t *testing.T) {
	for _, which := range []int{0, 1} {
		t.Run([]string{"keeper", "extra"}[which], func(t *testing.T) {
			_, matches, paths := matchedFolder(t)
			for _, selection := range [][]string{nil, {"/foreign"}, {paths[0], paths[1]}, {paths[0], paths[0]}} {
				if matches.RevalidateSelection(context.Background(), selection) == nil {
					t.Fatal("invalid selection admitted")
				}
			}
			before, err := os.Stat(paths[which])
			if err != nil {
				t.Fatal(err)
			}
			file, err := os.OpenFile(paths[which], os.O_WRONLY, 0)
			if err != nil {
				t.Fatal(err)
			}
			_, writeErr := file.WriteAt([]byte{42}, 1234)
			closeErr := file.Close()
			if writeErr != nil || closeErr != nil {
				t.Fatalf("fixture edit: %v, %v", writeErr, closeErr)
			}
			if err := os.Chtimes(paths[which], before.ModTime(), before.ModTime()); err != nil {
				t.Fatal(err)
			}
			if matches.RevalidateSelection(context.Background(), []string{paths[0]}) == nil {
				t.Fatal("same-size/mtime content edit retained review eligibility")
			}
		})
	}
}

func replaceInnerWithAlias(t *testing.T, paths []string) {
	t.Helper()
	dir := filepath.Dir(paths[0])
	moved := dir + "-retired"
	if err := os.Rename(dir, moved); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(moved, dir); err != nil {
		t.Fatal(err)
	}
}

func TestFolderSelectionRejectsChangedAncestryWithIdenticalFileStamps(t *testing.T) {
	inventory, matches, paths := matchedFolder(t)
	replaceInnerWithAlias(t, paths)
	if err := inventory.Revalidate(context.Background()); err != nil {
		t.Fatalf("fixture changed the selected root, not just nested ancestry: %v", err)
	}
	for _, copy := range matches.Snapshot().Groups[0].Copies {
		if err := copy.Stamp.Check(copy.Path); err != nil {
			t.Fatalf("fixture changed leaf stamp: %v", err)
		}
	}
	if matches.RevalidateSelection(context.Background(), []string{paths[0]}) == nil {
		t.Fatal("unchanged leaf stamps bypassed changed parent identity")
	}
}

func TestFolderMatchingRejectsAncestryReplacementBetweenContentPasses(t *testing.T) {
	inventory, _, paths := matchedFolder(t)
	changed := false
	matches, err := inventory.Find(context.Background(), 1<<20, "", func(p Progress) {
		if p.Phase == "sample" && p.Done == p.Total && !changed {
			changed = true
			replaceInnerWithAlias(t, paths)
		}
	})
	if err != nil {
		t.Fatal(err)
	}
	report := matches.Snapshot()
	if !changed || len(report.Groups) != 0 || report.Skipped != 2 {
		t.Fatalf("changed ancestry became exact matches: %+v", report)
	}
}

func TestFolderMatchingCancellationAndNewHardlinkNeverPublishMatches(t *testing.T) {
	inventory, _, paths := matchedFolder(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	if result, err := inventory.Find(ctx, 1<<20, "", func(Progress) { cancel() }); result != nil || !errors.Is(err, context.Canceled) {
		t.Fatalf("cancelled search published: %+v %v", result, err)
	}
	if err := os.Link(paths[0], filepath.Join(t.TempDir(), "new-hardlink")); err != nil {
		t.Fatal(err)
	}
	matches, err := inventory.Find(context.Background(), 1<<20, "", nil)
	if err != nil {
		t.Fatal(err)
	}
	if report := matches.Snapshot(); len(report.Groups) != 0 || report.Skipped != 1 {
		t.Fatalf("newly shared data treated as reclaimable copies: %+v", report)
	}
}

func TestFolderReaderProofQuotaCancelsBeforeContentRead(t *testing.T) {
	inventory, _, paths := matchedFolder(t)
	ctx, cancel := context.WithCancelCause(context.Background())
	defer cancel(nil)
	reader := folderReader{root: inventory.location, cancel: cancel, parents: map[string]walk.InspectionLocation{}, bytes: folderProofBytes}
	candidate := cand{path: paths[0], size: 2 << 20}
	if _, err := reader.read(ctx, &candidate, true, &digestBuffer{}); !errors.Is(err, ErrFolderProofLimit) || !errors.Is(context.Cause(ctx), ErrFolderProofLimit) || candidate.stamp != nil {
		t.Fatalf("proof budget did not stop content work: %v", err)
	}
}

func TestFolderSelectionDoesNotDependOnUnselectedFileContent(t *testing.T) {
	root := t.TempDir()
	for group := range 2 {
		for copy := range 2 {
			write(t, filepath.Join(root, fmt.Sprintf("group-%d/copy-%d", group, copy)), content(byte(group+1), 2<<20))
		}
	}
	inventory, err := InspectFolder(context.Background(), root, nil)
	if err != nil {
		t.Fatal(err)
	}
	matches, err := inventory.Find(context.Background(), 1<<20, "", nil)
	if err != nil {
		t.Fatal(err)
	}
	selected := filepath.Join(root, "group-0/copy-0")
	unselected := filepath.Join(root, "group-1/copy-0")
	if err := os.WriteFile(unselected, content(9, 2<<20), 0600); err != nil {
		t.Fatal(err)
	}
	if err := matches.RevalidateSelection(context.Background(), []string{selected}); err != nil {
		t.Fatalf("unselected content invalidated an intact selected group: %v", err)
	}
	if err := matches.RevalidateSelection(context.Background(), []string{unselected}); err == nil {
		t.Fatal("changed selected group passed")
	}
}

// Warm content/metadata fixture only; excludes discovery, GUI and cold storage.
func BenchmarkFolderMatching(b *testing.B) {
	root := b.TempDir()
	for group := range 8 {
		dir := filepath.Join(root, fmt.Sprintf("group-%d", group))
		if err := os.MkdirAll(dir, 0700); err != nil {
			b.Fatal(err)
		}
		data := content(byte(group+1), 1<<20)
		for copy := range 2 {
			if err := os.WriteFile(filepath.Join(dir, fmt.Sprint(copy)), data, 0600); err != nil {
				b.Fatal(err)
			}
		}
	}
	inventory, err := InspectFolder(context.Background(), root, nil)
	if err != nil {
		b.Fatal(err)
	}
	b.Run("existing-reader", func(b *testing.B) {
		b.ReportAllocs()
		for range b.N {
			result, err := Find(context.Background(), inventory.tree, volume.Firmlinks{}, inventory.tree.Root(), 1<<20, nil)
			if err != nil || len(result.Groups) != 8 {
				b.Fatalf("matches: %d, %v", len(result.Groups), err)
			}
		}
	})
	b.Run("owned-parent-proofs", func(b *testing.B) {
		b.ReportAllocs()
		for range b.N {
			matches, err := inventory.Find(context.Background(), 1<<20, "", nil)
			if err != nil || len(matches.result.Groups) != 8 {
				b.Fatal("owned matches", err)
			}
			b.ReportMetric(float64(matches.RetainedBytes()), "retained-B")
		}
	})
}

func BenchmarkSmallFolderReferenceInventory(b *testing.B) {
	ctx, root := context.Background(), b.TempDir()
	reference := filepath.Join(root, "Original.png")
	data := content(4, 48<<10)
	for _, path := range []string{reference, filepath.Join(root, "Copy.png")} {
		if err := os.WriteFile(path, data, 0600); err != nil {
			b.Fatal(err)
		}
	}
	for index := range 8_000 {
		path := filepath.Join(root, fmt.Sprintf("note-%d.txt", index))
		if err := os.WriteFile(path, []byte("unrelated small entry"), 0600); err != nil {
			b.Fatal(err)
		}
	}
	for _, scenario := range []struct {
		name string
		keep bool
	}{{"size-peers", false}, {"all-individual-files", true}} {
		b.Run(scenario.name, func(b *testing.B) {
			b.ReportAllocs()
			for range b.N {
				inventory, err := inspectFolder(ctx, root, reference, nil, scenario.keep, nil)
				if err != nil {
					b.Fatal(err)
				}
				result, err := inventory.Find(ctx, 0, reference, nil)
				if err != nil || len(result.result.Groups) != 1 || len(result.result.Groups[0].Copies) != 2 {
					b.Fatal("exact reference search failed", err)
				}
				b.ReportMetric(float64(inventory.tree.Len()), "tree-nodes")
			}
		})
	}
}
