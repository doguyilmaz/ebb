package storage

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"syscall"
	"testing"
)

func TestDropboxReadsOnlyBoundedLocalSettings(t *testing.T) {
	home := t.TempDir()
	settings := filepath.Join(home, ".dropbox")
	path := filepath.Join(settings, "info.json")
	if err := os.Mkdir(settings, 0700); err != nil {
		t.Fatal(err)
	}
	read := func(want []string, valid bool) {
		t.Helper()
		got, err := DropboxFolders(context.Background(), home)
		if !reflect.DeepEqual(got, want) || (err == nil) != valid {
			t.Fatalf("got %q %v, want %q valid=%v", got, err, want, valid)
		}
	}
	read(nil, true)
	for _, data := range []string{`{"personal":{"path":"relative"}}`, `{"business":{"path":"/a/../b"}}`, "null", "{", strings.Repeat(" ", 65537)} {
		if err := os.WriteFile(path, []byte(data), 0600); err != nil {
			t.Fatal(err)
		}
		read(nil, false)
	}
	record := `{"personal":{"path":"/a"},"business":{"path":"/a"},"other":{"path":"/ignored"}}`
	if err := os.WriteFile(path, []byte(record), 0600); err != nil {
		t.Fatal(err)
	}
	read([]string{"/a"}, true)
	alt := filepath.Join(home, "elsewhere")
	if err := os.Rename(path, alt); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(alt, path); err != nil {
		t.Fatal(err)
	}
	read(nil, false)
	if err := os.Remove(path); err != nil {
		t.Fatal(err)
	}
	if err := syscall.Mkfifo(path, 0600); err != nil {
		t.Fatal(err)
	}
	read(nil, false)
}

func TestDropboxRegistrationWithAliasedRoot(t *testing.T) {
	home, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	folder := filepath.Join(home, ".dropbox")
	if err := os.Mkdir(folder, 0700); err != nil {
		t.Fatal(err)
	}
	alias := filepath.Join(home, "shortcut")
	if err := os.Symlink(home, alias); err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(alias, "business")
	data, err := json.Marshal(map[string]any{"business": map[string]string{"path": path}})
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(folder, "info.json"), data, 0600); err != nil {
		t.Fatal(err)
	}
	roots, err := DropboxFolders(context.Background(), home)
	if err == nil || len(roots) != 1 || roots[0] != path {
		t.Fatalf("ambiguous registered folder: %v, %v", roots, err)
	}
}

func BenchmarkDropboxRegistration(b *testing.B) {
	home := b.TempDir()
	settings := filepath.Join(home, ".dropbox")
	if err := os.Mkdir(settings, 0700); err != nil {
		b.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(settings, "info.json"), []byte(`{"business":{"path":"/Volumes/Work/Deliveries"}}`), 0600); err != nil {
		b.Fatal(err)
	}
	b.ReportAllocs()
	b.ResetTimer()
	for b.Loop() {
		if roots, err := DropboxFolders(context.Background(), home); err != nil || len(roots) != 1 {
			b.Fatal(err)
		}
	}
}
