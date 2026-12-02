package apps

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// These fixtures contain metadata only: catalogue discovery must not measure
// bundle contents or start an executable/external metadata process.
func catalogueBundle(t testing.TB, root, name, id string) string {
	t.Helper()
	path := filepath.Join(root, name)
	dir := filepath.Join(path, "Contents")
	if err := os.MkdirAll(dir, 0700); err != nil {
		t.Fatal(err)
	}
	data := fmt.Sprintf(`<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>%s</string><key>CFBundleDisplayName</key><string>Café 東京</string><key>CFBundleName</key><string>Fallback</string><key>CFBundleShortVersionString</key><string>2026.11-beta</string><key>CFBundleExecutable</key><string>Example</string></dict></plist>`, id)
	if err := os.WriteFile(filepath.Join(dir, "Info.plist"), []byte(data), 0600); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestBundleMetadataBindsReadAndPreservesUnknownSize(t *testing.T) {
	path := catalogueBundle(t, t.TempDir(), "Example.APP", "com.example.Example")
	b, err := ReadBundle(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	if b.Name != "Café 東京" || b.BundleID != "com.example.Example" || b.Version != "2026.11-beta" || b.Executable != "Example" || b.Path != path || b.Apple {
		t.Fatalf("metadata: %+v", b)
	}
	if err := b.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	data, err := json.Marshal(b)
	if err != nil {
		t.Fatal(err)
	}
	var fields map[string]any
	if err := json.Unmarshal(data, &fields); err != nil {
		t.Fatal(err)
	}
	for _, key := range []string{"bytes", "alloc", "stamp", "digest"} {
		if _, exists := fields[key]; exists {
			t.Fatalf("catalogue invented size or exposed private evidence: %s", data)
		}
	}
	var decoded Bundle
	if err := json.Unmarshal(data, &decoded); err != nil {
		t.Fatal(err)
	}
	if decoded.Revalidate(context.Background()) == nil || (Bundle{}).Revalidate(context.Background()) == nil {
		t.Fatal("client metadata became identity evidence")
	}
	b.Name = "changed by caller"
	if b.Revalidate(context.Background()) == nil {
		t.Fatal("modified public fields were trusted")
	}
}

func TestBundleRevalidationDetectsMetadataAndDirectoryReplacement(t *testing.T) {
	for _, mutation := range []string{"same-size-restored-mtime", "metadata-directory", "bundle-directory"} {
		t.Run(mutation, func(t *testing.T) {
			root := t.TempDir()
			path := catalogueBundle(t, root, "Example.app", "com.example.Example")
			b, err := ReadBundle(context.Background(), path)
			if err != nil {
				t.Fatal(err)
			}
			switch mutation {
			case "same-size-restored-mtime":
				info := filepath.Join(path, "Contents", "Info.plist")
				before, err := os.Stat(info)
				if err != nil {
					t.Fatal(err)
				}
				data, err := os.ReadFile(info)
				if err != nil {
					t.Fatal(err)
				}
				data = []byte(strings.Replace(string(data), "2026.11-beta", "2026.12-beta", 1))
				if err := os.WriteFile(info, data, 0600); err != nil {
					t.Fatal(err)
				}
				if err := os.Chtimes(info, before.ModTime(), before.ModTime()); err != nil {
					t.Fatal(err)
				}
			case "metadata-directory":
				if err := os.Rename(filepath.Join(path, "Contents"), filepath.Join(path, "OldContents")); err != nil {
					t.Fatal(err)
				}
				catalogueBundle(t, root, "Example.app", "com.example.Example")
			case "bundle-directory":
				if err := os.Rename(path, path+".old"); err != nil {
					t.Fatal(err)
				}
				catalogueBundle(t, root, "Example.app", "com.example.Example")
			}
			if b.Revalidate(context.Background()) == nil {
				t.Fatal("replacement retained an old identity")
			}
		})
	}
}

func TestBundleMetadataLinksStayInsideSelectedBundle(t *testing.T) {
	root := t.TempDir()
	outside := catalogueBundle(t, root, "Outside.app", "com.example.Outside")
	for _, kind := range []string{"bundle-link", "external-directory", "external-plist", "internal-wrapped-link"} {
		t.Run(kind, func(t *testing.T) {
			path := filepath.Join(t.TempDir(), "Chosen.app")
			if kind == "bundle-link" {
				if err := os.Symlink(outside, path); err != nil {
					t.Fatal(err)
				}
			} else {
				if err := os.MkdirAll(path, 0700); err != nil {
					t.Fatal(err)
				}
				switch kind {
				case "external-directory":
					if err := os.Symlink(filepath.Join(outside, "Contents"), filepath.Join(path, "Contents")); err != nil {
						t.Fatal(err)
					}
				case "external-plist":
					if err := os.Mkdir(filepath.Join(path, "Contents"), 0700); err != nil {
						t.Fatal(err)
					}
					if err := os.Symlink(filepath.Join(outside, "Contents", "Info.plist"), filepath.Join(path, "Contents", "Info.plist")); err != nil {
						t.Fatal(err)
					}
				case "internal-wrapped-link":
					inside := catalogueBundle(t, path, "Wrapper.app", "com.example.Wrapped")
					if err := os.Symlink(filepath.Join(filepath.Base(inside), "Contents"), filepath.Join(path, "WrappedBundle")); err != nil {
						t.Fatal(err)
					}
				}
			}
			b, err := ReadBundle(context.Background(), path)
			if kind == "internal-wrapped-link" {
				if err != nil || b.BundleID != "com.example.Wrapped" {
					t.Fatalf("safe internal wrapper: %+v %v", b, err)
				}
				if err := b.Revalidate(context.Background()); err != nil {
					t.Fatal(err)
				}
			} else if err == nil {
				t.Fatalf("outside metadata accepted: %+v", b)
			}
		})
	}
}

func TestBundleMetadataReadKeepsItsDirectoryBinding(t *testing.T) {
	path := catalogueBundle(t, t.TempDir(), "Harbor.app", "com.example.Harbor")
	contents := filepath.Join(path, "Contents")
	_, err := readBundle(context.Background(), path, func(int64) bool {
		if err := os.Rename(contents, filepath.Join(path, "Earlier")); err != nil {
			t.Fatal(err)
		}
		if err := os.Mkdir(contents, 0700); err != nil {
			t.Fatal(err)
		}
		return true
	})
	if err == nil {
		t.Fatal("accepted a metadata read after Contents was replaced")
	}
}

func TestBundlePlistReadRequiresTheObservedLength(t *testing.T) {
	for _, size := range []int64{32, 64, 128, 1 << 20} {
		t.Run(fmt.Sprint(size), func(t *testing.T) {
			file, err := os.CreateTemp(t.TempDir(), "Info.plist")
			if err != nil {
				t.Fatal(err)
			}
			defer file.Close()
			initial := int64(64)
			if size == 1<<20 {
				initial = size
			}
			if err := file.Truncate(initial); err != nil {
				t.Fatal(err)
			}
			observed, err := file.Stat()
			if err != nil {
				t.Fatal(err)
			}
			data, _, err := readBundlePlist(file, observed, func(n int64) bool {
				if n != initial {
					t.Fatalf("reserved %d bytes for %d-byte file", n, initial)
				}
				if size != initial {
					if err := file.Truncate(size); err != nil {
						t.Fatal(err)
					}
				}
				return true
			})
			if size == initial {
				if err != nil || int64(len(data)) != size {
					t.Fatalf("unchanged file: %d bytes, %v", len(data), err)
				}
			} else if err == nil {
				t.Fatal("accepted a changed file length")
			}
		})
	}
}

func TestBundleRejectsInvalidPathsMetadataAndReadBudget(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := ReadBundle(ctx, "/missing.app"); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancellation: %v", err)
	}
	for _, path := range []string{"Example.app", "/tmp/../Example.app", "/tmp/Example", "/tmp/Bad\xff.app"} {
		if _, err := ReadBundle(context.Background(), path); err == nil {
			t.Fatalf("accepted %q", path)
		}
	}
	for _, kind := range []string{"missing", "directory", "oversize", "invalid-id", "invalid-executable", "budget"} {
		t.Run(kind, func(t *testing.T) {
			path := catalogueBundle(t, t.TempDir(), "Example.app", "com.example.Example")
			info := filepath.Join(path, "Contents", "Info.plist")
			switch kind {
			case "missing":
				if err := os.Remove(info); err != nil {
					t.Fatal(err)
				}
			case "directory":
				if err := os.Remove(info); err != nil {
					t.Fatal(err)
				}
				if err := os.Mkdir(info, 0700); err != nil {
					t.Fatal(err)
				}
			case "oversize":
				if err := os.Truncate(info, (1<<20)+1); err != nil {
					t.Fatal(err)
				}
			case "invalid-id", "invalid-executable":
				data, err := os.ReadFile(info)
				if err != nil {
					t.Fatal(err)
				}
				from, to := "com.example.Example", "com.example.Example/bad"
				if kind == "invalid-executable" {
					from, to = "<string>Example</string>", "<string>../Example</string>"
				}
				if err := os.WriteFile(info, []byte(strings.Replace(string(data), from, to, 1)), 0600); err != nil {
					t.Fatal(err)
				}
			}
			var reserve func(int64) bool
			if kind == "budget" {
				reserve = func(int64) bool { return false }
			}
			if _, err := readBundle(context.Background(), path, reserve); err == nil {
				t.Fatal("invalid or unbudgeted metadata accepted")
			}
		})
	}
}
