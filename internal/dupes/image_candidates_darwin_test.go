//go:build darwin

package dupes

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"image"
	"image/color"
	"image/png"
	"os"
	"path/filepath"
	"slices"
	"syscall"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/walk"
)

func candidatePNG(t testing.TB) []byte {
	t.Helper()
	bitmap := image.NewRGBA(image.Rect(0, 0, 32, 24))
	for y := 0; y < 24; y++ {
		for x := 0; x < 32; x++ {
			bitmap.SetRGBA(x, y, color.RGBA{uint8(x * 8), uint8(y * 10), 128, 255})
		}
	}
	var encoded bytes.Buffer
	if err := png.Encode(&encoded, bitmap); err != nil {
		t.Fatal(err)
	}
	return encoded.Bytes()
}

func TestImageCandidatesIncludeSmallImagesWithOwnedImmutableMetadata(t *testing.T) {
	root := t.TempDir()
	data := candidatePNG(t)
	paths := []string{filepath.Join(root, "Albums", "one.PNG"), filepath.Join(root, "Albums", "two.png")}
	for _, path := range paths {
		write(t, path, data)
	}
	hardlink := filepath.Join(root, "Albums", "linked.png")
	if err := os.Link(paths[0], hardlink); err != nil {
		t.Fatal(err)
	}
	paths = append(paths, hardlink)
	slices.Sort(paths)
	write(t, filepath.Join(root, "notes.txt"), []byte("not a picture"))
	owner, err := InspectImageCandidates(context.Background(), root, nil)
	if err != nil {
		t.Fatal(err)
	}
	report := owner.Snapshot()
	if report.Root != root || len(report.Candidates) != 3 || len(report.Skipped) != 0 || report.NonImageFiles != 1 || report.EncodedBytes != uint64(3*len(data)) || report.IncompleteDirectories != 0 {
		t.Fatalf("unexpected report: %+v", report)
	}
	for n, candidate := range report.Candidates {
		if candidate.Path != paths[n] || candidate.LogicalBytes != uint64(len(data)) || candidate.Stamp.Check(candidate.Path) != nil {
			t.Fatalf("wrong observation: %+v", candidate)
		}
		if _, err := owner.RevalidateImage(context.Background(), candidate.Path); err != nil {
			t.Fatal(err)
		}
		current, err := os.ReadFile(candidate.Path)
		if err != nil || !bytes.Equal(data, current) {
			t.Fatal("discovery changed data", err)
		}
	}
	if owner.RetainedBytes() < owner.location.RetainedBytes() {
		t.Fatal("missing provenance cost")
	}
	report.Candidates[0].Path = "/foreign"
	report.Candidates[0].Stamp.Ino = 0
	if owner.Snapshot().Candidates[0].Path != paths[0] || owner.Snapshot().Candidates[0].Stamp.Ino == 0 {
		t.Fatal("snapshot aliases owner")
	}
	serialized, err := json.Marshal(owner)
	if err != nil {
		t.Fatal(err)
	}
	var forged ImageCandidates
	if err := json.Unmarshal(serialized, &forged); err != nil {
		t.Fatal(err)
	}
	if forged.Revalidate(context.Background()) == nil {
		t.Fatal("JSON manufactured provenance")
	}
	if _, err := owner.RevalidateImage(context.Background(), filepath.Join(root, "notes.txt")); !errors.Is(err, ErrImageCandidateUnavailable) {
		t.Fatal("foreign path admitted", err)
	}
	// Existing exact folder search still folds these sub-1-MiB entries.
	exact, err := InspectFolder(context.Background(), root, nil)
	if err != nil {
		t.Fatal(err)
	}
	if _, found := exact.tree.Lookup(paths[0]); found {
		t.Fatal("exact inventory default changed")
	}
}

func TestImageCandidatesKeepExclusionsAndExplainUnusableEntries(t *testing.T) {
	root := t.TempDir()
	data := candidatePNG(t)
	good := filepath.Join(root, "Pictures", "good.png")
	write(t, good, data)
	for _, directory := range []string{"Library/Caches", "Tool.app/Contents", ".hidden", "node_modules/pkg"} {
		write(t, filepath.Join(root, directory, "hidden.png"), data)
	}
	empty := filepath.Join(root, "empty.png")
	write(t, empty, nil)
	alias := filepath.Join(root, "alias.png")
	if err := os.Symlink(good, alias); err != nil {
		t.Fatal(err)
	}
	pipe := filepath.Join(root, "pipe.png")
	if err := syscall.Mkfifo(pipe, 0600); err != nil {
		t.Fatal(err)
	}
	large := filepath.Join(root, "large.png")
	f, err := os.Create(large)
	if err != nil {
		t.Fatal(err)
	}
	err = f.Truncate(int64(MaxImageFileBytes + 1))
	closeErr := f.Close()
	if err != nil || closeErr != nil {
		t.Fatal(err, closeErr)
	}
	owner, err := InspectImageCandidates(context.Background(), root, nil)
	if err != nil {
		t.Fatal(err)
	}
	report := owner.Snapshot()
	if len(report.Candidates) != 1 || report.Candidates[0].Path != good || report.IncompleteDirectories == 0 {
		t.Fatalf("excluded content admitted: %+v", report)
	}
	reasons := map[string]string{}
	for _, skip := range report.Skipped {
		reasons[filepath.Base(skip.Path)] = skip.Reason
	}
	if len(reasons) != 4 || reasons["empty.png"] != "empty" || reasons["alias.png"] != "unavailable" || reasons["pipe.png"] != "unavailable" || reasons["large.png"] != "too-large" {
		t.Fatalf("unexpected skip reasons: %+v", reasons)
	}
}

func TestImageCandidateLimitNeverReturnsTruncatedSuccess(t *testing.T) {
	root := t.TempDir()
	// Empty image paths are still charged, preventing unbounded skip reports.
	for n := 0; n <= MaxImageCandidates; n++ {
		if err := os.WriteFile(filepath.Join(root, fmt.Sprintf("%05d.png", n)), nil, 0600); err != nil {
			t.Fatal(err)
		}
	}
	if owner, err := InspectImageCandidates(context.Background(), root, nil); owner != nil || !errors.Is(err, ErrImageCandidateLimit) {
		t.Fatalf("partial result: %v, %v", owner, err)
	}
}

func TestPDFCandidateLimitCountsSkippedDocuments(t *testing.T) {
	root := t.TempDir()
	for n := range MaxPDFCandidates {
		if err := os.WriteFile(filepath.Join(root, fmt.Sprintf("%05d.pdf", n)), nil, 0600); err != nil {
			t.Fatal(err)
		}
	}
	owner, err := InspectPDFCandidates(context.Background(), root, nil)
	if err != nil || owner == nil || len(owner.report.Skipped) != MaxPDFCandidates {
		t.Fatalf("PDF limit boundary: %v", err)
	}
	if err := os.WriteFile(filepath.Join(root, "overflow.PDF"), []byte("pdf fixture"), 0600); err != nil {
		t.Fatal(err)
	}
	if owner, err := InspectPDFCandidates(context.Background(), root, nil); owner != nil || !errors.Is(err, ErrImageCandidateLimit) {
		t.Fatalf("partial PDF result: %v, %v", owner, err)
	}
}

func TestImageCandidateCatalogDoesNotConfuseMetadataWithContentWorkBudgets(t *testing.T) {
	root := t.TempDir()
	// Sparse fixtures exceed a 512-MiB analyzer batch without allocating or
	// reading that content. Their image format is for the decoder to validate.
	for n := 0; n < 17; n++ {
		f, err := os.Create(filepath.Join(root, fmt.Sprintf("large-%02d.png", n)))
		if err != nil {
			t.Fatal(err)
		}
		err = f.Truncate(int64(MaxImageFileBytes))
		closeErr := f.Close()
		if err != nil || closeErr != nil {
			t.Fatal(err, closeErr)
		}
	}
	for n := 0; n < 600; n++ {
		write(t, filepath.Join(root, fmt.Sprintf("small-%03d.png", n)), []byte{1})
	}
	owner, err := InspectImageCandidates(context.Background(), root, nil)
	if err != nil {
		t.Fatal(err)
	}
	report := owner.Snapshot()
	if len(report.Candidates) != 617 || len(report.Skipped) != 0 || report.EncodedBytes != 17*MaxImageFileBytes+600 {
		t.Fatalf("catalog was silently constrained to one work batch: %+v", report)
	}
}

func TestImageCandidateChangesAndCancellationInvalidateTheOwner(t *testing.T) {
	for _, mode := range []string{"file", "ancestor", "root"} {
		t.Run(mode, func(t *testing.T) {
			root := t.TempDir()
			path := filepath.Join(root, "Pictures", "Nested", "one.png")
			write(t, path, candidatePNG(t))
			owner, err := InspectImageCandidates(context.Background(), root, nil)
			if err != nil {
				t.Fatal(err)
			}
			switch mode {
			case "file":
				info, err := os.Stat(path)
				if err != nil {
					t.Fatal(err)
				}
				f, err := os.OpenFile(path, os.O_WRONLY, 0)
				if err != nil {
					t.Fatal(err)
				}
				_, err = f.WriteAt([]byte{42}, 16)
				closeErr := f.Close()
				if err != nil || closeErr != nil {
					t.Fatal(err, closeErr)
				}
				if err := os.Chtimes(path, info.ModTime(), info.ModTime()); err != nil {
					t.Fatal(err)
				}
			case "ancestor":
				replaceInnerWithAlias(t, []string{path})
				if err := owner.Snapshot().Candidates[0].Stamp.Check(path); err != nil {
					t.Fatal("test must preserve leaf identity", err)
				}
			case "root":
				if err := os.Rename(root, root+"-retired"); err != nil {
					t.Fatal(err)
				}
				t.Cleanup(func() { _ = os.RemoveAll(root + "-retired") })
				if err := os.Mkdir(root, 0700); err != nil {
					t.Fatal(err)
				}
			}
			if owner.Revalidate(context.Background()) == nil {
				t.Fatal("changed inventory still admitted")
			}
			if _, err := owner.RevalidateImage(context.Background(), path); err == nil {
				t.Fatal("changed image still admitted")
			}
		})
	}
	root := t.TempDir()
	write(t, filepath.Join(root, "one.png"), candidatePNG(t))
	ctx, cancel := context.WithCancel(context.Background())
	owner, err := InspectImageCandidates(ctx, root, func(walk.Progress) { cancel() })
	cancel()
	if owner != nil || !errors.Is(err, context.Canceled) {
		t.Fatalf("cancelled inventory published: %v", err)
	}
}

func TestImageCandidatesRecaptureFreshMetadataAndRejectChangedParents(t *testing.T) {
	root := t.TempDir()
	path := filepath.Join(root, "Pictures", "Nested", "one.png")
	write(t, path, candidatePNG(t))
	inventory, err := inspectFolder(context.Background(), root, "", nil, true, nil)
	if err != nil {
		t.Fatal(err)
	}
	replaceInnerWithAlias(t, []string{path})
	owner, err := visualCandidates(context.Background(), inventory, false, time.Now(), nil)
	if err != nil {
		t.Fatal(err)
	}
	report := owner.Snapshot()
	if len(report.Candidates) != 0 || len(report.Skipped) != 1 || report.Skipped[0].Reason != "location-unavailable" {
		t.Fatalf("replaced ancestry admitted: %+v", report)
	}
}

func BenchmarkImageCandidateInventory(b *testing.B) {
	for _, count := range []int{64, 256, 2048} {
		b.Run(fmt.Sprint(count), func(b *testing.B) {
			root := b.TempDir()
			data := candidatePNG(b)
			for n := 0; n < count; n++ {
				folder := filepath.Join(root, fmt.Sprintf("album-%d", n/32))
				if err := os.MkdirAll(folder, 0700); err != nil {
					b.Fatal(err)
				}
				if err := os.WriteFile(filepath.Join(folder, fmt.Sprintf("%04d.png", n)), data, 0600); err != nil {
					b.Fatal(err)
				}
			}
			b.ReportAllocs()
			b.ResetTimer()
			for range b.N {
				owner, err := InspectImageCandidates(context.Background(), root, nil)
				if err != nil || len(owner.report.Candidates) != count {
					b.Fatal("inventory failed", err)
				}
				b.ReportMetric(float64(owner.RetainedBytes()), "retained-B")
			}
		})
	}
}

func TestImageCandidateFinalPublicationRejectsLateChangesAndCancellation(t *testing.T) {
	for _, mode := range []string{"cancel", "replace-parent"} {
		t.Run(mode, func(t *testing.T) {
			root := t.TempDir()
			path := filepath.Join(root, "Pictures", "Nested", "one.png")
			write(t, path, candidatePNG(t))
			ctx, cancel := context.WithCancel(context.Background())
			defer cancel()
			changed := false
			owner, err := InspectImageCandidates(ctx, root, func(p walk.Progress) {
				if p.Phase != "checking-images" || p.Files != 1 || changed {
					return
				}
				changed = true
				if mode == "cancel" {
					cancel()
				} else {
					replaceInnerWithAlias(t, []string{path})
				}
			})
			if !changed || owner != nil || err == nil {
				t.Fatalf("late change published: %v, %v", changed, err)
			}
			if mode == "cancel" && !errors.Is(err, context.Canceled) {
				t.Fatal("cancellation lost", err)
			}
		})
	}
}
