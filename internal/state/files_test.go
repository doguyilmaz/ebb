package state

import (
	"errors"
	"io"
	"os"
	"path/filepath"
	"testing"
)

func TestAtomicStreamKeepsOldFileUntilTheWriteSucceeds(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "last.tree")
	if err := WriteAtomic(path, []byte("previous"), 0o600); err != nil {
		t.Fatal(err)
	}
	assertContent := func(want string) {
		t.Helper()
		data, err := os.ReadFile(path)
		if err != nil || string(data) != want {
			t.Fatalf("read %q, want %q: %v", data, want, err)
		}
	}
	interrupted := errors.New("encoding interrupted")
	err := WriteAtomicFrom(path, 0o600, func(w io.Writer) error {
		if _, err := io.WriteString(w, "partial"); err != nil {
			return err
		}
		assertContent("previous")
		return interrupted
	})
	if !errors.Is(err, interrupted) {
		t.Fatalf("write error lost: %v", err)
	}
	assertContent("previous")
	entries, err := os.ReadDir(dir)
	if err != nil || len(entries) != 1 || entries[0].Name() != "last.tree" {
		t.Fatalf("failed stream left a temporary file: %v, %v", entries, err)
	}
	if err := WriteAtomicFrom(path, 0o600, func(w io.Writer) error {
		_, err := io.WriteString(w, "replacement")
		return err
	}); err != nil {
		t.Fatal(err)
	}
	assertContent("replacement")
	if info, err := os.Stat(path); err != nil || info.Mode().Perm() != 0o600 {
		t.Fatalf("private permissions were lost: %v, %v", info, err)
	}
}
