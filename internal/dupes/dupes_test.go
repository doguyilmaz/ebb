package dupes

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"testing/synctest"
	"time"

	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func write(t *testing.T, p string, b []byte) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(p, b, 0o644); err != nil {
		t.Fatal(err)
	}
}

func content(seed byte, n int) []byte {
	b := make([]byte, n)
	for i := range b {
		b[i] = seed + byte(i%251)
	}
	return b
}

func TestFindGroupsIdenticalFilesOnly(t *testing.T) {
	root := t.TempDir()
	a := content(1, 3<<20)
	write(t, filepath.Join(root, "Downloads", "movie.mp4"), a)
	write(t, filepath.Join(root, "Documents", "movie copy.mp4"), a)
	// Same size, same first and last 64 KiB, another middle: not a copy.
	b := bytes.Clone(a)
	b[len(b)/2] ^= 0xff
	write(t, filepath.Join(root, "Documents", "edited.mp4"), b)
	// Copies inside bundles, dot-folders and ~/Library belong to something else.
	write(t, filepath.Join(root, "Applications", "Tool.app", "Contents", "movie.mp4"), a)
	write(t, filepath.Join(root, "Parallels", "Win.pvm", "disk.hds", "movie.mp4"), a)
	write(t, filepath.Join(root, "Backup.sparsebundle", "bands", "0"), a)
	write(t, filepath.Join(root, ".cache", "movie.mp4"), a)
	write(t, filepath.Join(root, "Library", "Caches", "movie.mp4"), a)
	// A hardlink already shares its data.
	if err := os.Link(filepath.Join(root, "Downloads", "movie.mp4"), filepath.Join(root, "Downloads", "link.mp4")); err != nil {
		t.Fatal(err)
	}
	small := content(9, 512<<10)
	write(t, filepath.Join(root, "small1"), small)
	write(t, filepath.Join(root, "small2"), small)

	scan, err := walk.Scan(context.Background(), walk.Options{Root: root}, time.Hour, nil)
	if err != nil {
		t.Fatal(err)
	}
	var events []Progress
	res, err := Find(context.Background(), scan.Tree, volume.Firmlinks{}, scan.Tree.Root(), 1<<20, func(p Progress) { events = append(events, p) })
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Groups) != 1 {
		t.Fatalf("groups %+v", res.Groups)
	}
	if res.MinSize != 1<<20 {
		t.Fatalf("search threshold lost: %d", res.MinSize)
	}
	var names []string
	for _, c := range res.Groups[0].Copies {
		names = append(names, filepath.Base(c.Path))
	}
	slices.Sort(names)
	if len(names) != 2 || !slices.Contains(names, "movie copy.mp4") || slices.Contains(names, "edited.mp4") {
		t.Fatalf("copies %q", names)
	}
	if res.Wasted < 3<<20 || res.Groups[0].Size != 3<<20 {
		t.Fatalf("wasted %d size %d", res.Wasted, res.Groups[0].Size)
	}
	full := slices.IndexFunc(events, func(p Progress) bool { return p.Phase == "hash" })
	if full < 1 || events[0].Phase != "sample" || events[0].Done != 0 ||
		events[full].Done != 0 || events[full].ReadBytes != 0 || events[full].TotalBytes != 3*(3<<20) {
		t.Fatalf("missing phase boundaries or incorrect read budget: %+v", events)
	}
	last := events[len(events)-1]
	if last.Done != 3 || last.Total != 3 || last.ReadBytes != last.TotalBytes || last.TotalBytes != events[full].TotalBytes {
		t.Fatalf("incorrect whole-file progress: %+v", last)
	}
}

func TestFindStopsWhenCancelled(t *testing.T) {
	root := t.TempDir()
	a := content(3, 2<<20)
	for _, n := range []string{"a", "b", "c"} {
		write(t, filepath.Join(root, n), a)
	}
	scan, err := walk.Scan(context.Background(), walk.Options{Root: root}, time.Hour, nil)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := Find(ctx, scan.Tree, volume.Firmlinks{}, scan.Tree.Root(), 1<<20, nil); err == nil {
		t.Fatal("a cancelled search ends with its error")
	}
}

func TestFindStopsWhenCancelledDuringSeveralSizeGroups(t *testing.T) {
	root := t.TempDir()
	for i := 0; i < 100; i++ {
		size := int64(1<<20 + i*4096)
		for copy := 0; copy < 2; copy++ {
			p := filepath.Join(root, string(rune('a'+i/26))+string(rune('a'+i%26))+string(rune('0'+copy)))
			f, err := os.Create(p)
			if err != nil {
				t.Fatal(err)
			}
			if _, err := f.Write([]byte{byte(i + copy)}); err != nil {
				f.Close()
				t.Fatal(err)
			}
			if err := f.Truncate(size); err != nil {
				f.Close()
				t.Fatal(err)
			}
			if err := f.Close(); err != nil {
				t.Fatal(err)
			}
		}
	}
	scan, err := walk.Scan(context.Background(), walk.Options{Root: root, SmallThreshold: 1}, time.Hour, nil)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	if _, err := Find(ctx, scan.Tree, volume.Firmlinks{}, scan.Tree.Root(), 1<<20, func(p Progress) {
		if p.Done >= 64 {
			cancel()
		}
	}); !errors.Is(err, context.Canceled) {
		t.Fatalf("a stopped search with several groups returned %v", err)
	}
}

func TestDigestStopsMidFile(t *testing.T) {
	p := filepath.Join(t.TempDir(), "big")
	write(t, p, content(4, 3<<20))
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	var read int
	buffer := digestBuffer{onRead: func(n int) {
		read += n
		cancel()
	}}
	hash, _, err := readDigestWithOpener(ctx, p, 3<<20, false, &buffer, nil)
	if !errors.Is(err, context.Canceled) || hash != "" || read <= 0 || read > 1<<20 {
		t.Fatalf("cancelled digest returned %q after reading %d bytes: %v", hash, read, err)
	}
}

func TestWholeFileProgressAdvancesBeforeAnyFileFinishes(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		status := Progress{Phase: "hash", Total: 2, TotalBytes: 4 << 20}
		var events []Progress
		_, err := regroup(t.Context(), [][]cand{{{}, {}}}, status, func(p Progress) {
			events = append(events, p)
		}, func(_ *cand, buffer *digestBuffer) (string, error) {
			for range 2 {
				time.Sleep(250 * time.Millisecond)
				buffer.onRead(1 << 20)
			}
			return "matching", nil
		})
		if err != nil || len(events) < 3 || len(events) > 4 {
			t.Fatalf("unexpected progress frequency: %+v, %v", events, err)
		}
		firstRead := events[1]
		if firstRead.Done != 0 || firstRead.ReadBytes == 0 || firstRead.ReadBytes >= status.TotalBytes {
			t.Fatalf("missing progress during the first file: %+v", events)
		}
		last := events[len(events)-1]
		if last.Done != 2 || last.ReadBytes != status.TotalBytes {
			t.Fatalf("incomplete final progress: %+v", last)
		}
	})
}
