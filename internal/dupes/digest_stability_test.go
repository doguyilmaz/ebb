package dupes

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"os"
	"path/filepath"
	"syscall"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestDigestRefusesWrongSizes(t *testing.T) {
	root := t.TempDir()
	path := filepath.Join(root, "file")
	write(t, path, content(4, 1<<20))
	for _, sampled := range []bool{false, true} {
		if _, err := digest(context.Background(), path, 2<<20, sampled); err == nil {
			t.Fatalf("a stale size was accepted (sampled=%v)", sampled)
		}
	}
}

func TestDigestRefusesReplacementSymlinks(t *testing.T) {
	root := t.TempDir()
	path := filepath.Join(root, "file")
	write(t, path, content(4, 1<<20))
	link := filepath.Join(root, "replacement")
	if err := os.Symlink(path, link); err != nil {
		t.Fatal(err)
	}
	if _, err := digest(context.Background(), link, 1<<20, false); err == nil {
		t.Fatal("a replacement symlink was followed instead of refusing the candidate")
	}
}

func TestDigestDoesNotWaitForAFIFOWriter(t *testing.T) {
	path := filepath.Join(t.TempDir(), "replacement")
	if err := syscall.Mkfifo(path, 0o600); err != nil {
		t.Fatal(err)
	}
	done := make(chan error, 1)
	go func() { _, err := digest(context.Background(), path, 1<<20, false); done <- err }()
	select {
	case err := <-done:
		if err == nil {
			t.Fatal("a FIFO was treated as a regular file")
		}
	case <-time.After(time.Second):
		// Unblock an old reader before failing, so the red fixture leaves no
		// goroutine behind. The writer is nonblocking and never writes bytes.
		writer, err := os.OpenFile(path, os.O_WRONLY|syscall.O_NONBLOCK, 0)
		if err == nil {
			writer.Close()
		}
		select {
		case <-done:
		case <-time.After(time.Second):
		}
		t.Fatal("duplicate hashing waited for a FIFO writer")
	}
}

func TestSavedStampDetectsSameSizeEditsWithRestoredModificationTime(t *testing.T) {
	path := filepath.Join(t.TempDir(), "file")
	write(t, path, content(1, 1<<20))
	_, proof, err := readDigest(context.Background(), path, 1<<20, false)
	if err != nil {
		t.Fatal(err)
	}
	before, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	write(t, path, content(2, 1<<20))
	if err := os.Chtimes(path, before.ModTime(), before.ModTime()); err != nil {
		t.Fatal(err)
	}
	if err := proof.Check(path); err == nil {
		t.Fatal("a same-inode, same-size edit with restored mtime still matched the checked content")
	}
}

func TestFindPersistsTheFullDigestAndCheckedFileStamps(t *testing.T) {
	root := t.TempDir()
	data := content(9, 2<<20)
	for _, name := range []string{"a", "b"} {
		write(t, filepath.Join(root, name), data)
	}
	scan, err := walk.Scan(context.Background(), walk.Options{Root: root}, time.Hour, nil)
	if err != nil {
		t.Fatal(err)
	}
	result, err := Find(context.Background(), scan.Tree, volume.Firmlinks{}, scan.Tree.Root(), 1<<20, nil)
	if err != nil {
		t.Fatal(err)
	}
	if len(result.Groups) != 1 {
		t.Fatalf("expected one group, got %d", len(result.Groups))
	}
	hash := sha256.Sum256(data)
	if result.Verification != "stable-files-v1" || result.Groups[0].Hash != hex.EncodeToString(hash[:]) {
		t.Fatal("the saved group does not identify the fully checked content")
	}
	for _, copy := range result.Groups[0].Copies {
		if copy.Stamp == nil || !copy.Stamp.Verifiable() {
			t.Fatal("checked file stamp missing")
		}
		if err := copy.Stamp.Check(copy.Path); err != nil {
			t.Fatal(err)
		}
	}
}

func TestFindRejectsACandidateChangedBetweenSamplingAndFullHash(t *testing.T) {
	root := t.TempDir()
	data := content(9, 2<<20)
	for _, name := range []string{"a", "b"} {
		write(t, filepath.Join(root, name), data)
	}
	scan, err := walk.Scan(context.Background(), walk.Options{Root: root}, time.Hour, nil)
	if err != nil {
		t.Fatal(err)
	}
	changed := false
	result, err := Find(context.Background(), scan.Tree, volume.Firmlinks{}, scan.Tree.Root(), 1<<20, func(p Progress) {
		if p.Phase == "sample" && p.Done == p.Total && !changed {
			changed = true
			// Same bytes and size, but a new object at the old candidate path.
			path := filepath.Join(root, "a")
			if err := os.Rename(path, path+".old"); err != nil {
				t.Error(err)
				return
			}
			if err := os.WriteFile(path, data, 0o600); err != nil {
				t.Error(err)
			}
		}
	})
	if err != nil {
		t.Fatal(err)
	}
	if !changed || len(result.Groups) != 0 {
		t.Fatal("the two hash phases accepted different file objects as stable evidence")
	}
}
