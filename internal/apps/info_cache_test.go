package apps

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"sync"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestBundleInfoCacheReplacesUpdatedMetadataAndEvictsLeastRecent(t *testing.T) {
	cache := newBundleInfoCache(2)
	first := cacheKey{path: "/Applications/A.app/Contents/Info.plist", mtime: time.Unix(1, 0), size: 100}
	second := cacheKey{path: "/Applications/B.app/Contents/Info.plist", mtime: time.Unix(1, 0), size: 100}
	third := cacheKey{path: "/Applications/C.app/Contents/Info.plist", mtime: time.Unix(1, 0), size: 100}
	cache.store(first, info{id: "a", version: "1.0.0"})
	cache.store(second, info{id: "b"})
	updated := first
	updated.mtime = time.Unix(2, 0)
	if _, ok := cache.load(updated); ok {
		t.Fatal("stale metadata was returned for an updated plist")
	}
	cache.store(updated, info{id: "a", version: "1.0.1"})
	if _, ok := cache.load(first); ok {
		t.Fatal("old plist revision remained available")
	}
	cache.store(third, info{id: "c"})
	if _, ok := cache.load(second); ok {
		t.Fatal("least recent app was not evicted")
	}
	if value, ok := cache.load(updated); !ok || value.version != "1.0.1" {
		t.Fatalf("updated metadata was lost: %+v, %v", value, ok)
	}
	if len(cache.entries) != 2 || cache.recent.Len() != 2 {
		t.Fatal("cache exceeded its bound")
	}
}

func TestReadInfoReloadsAtomicallyReplacedPlistWithPreservedSizeAndTime(t *testing.T) {
	root := t.TempDir()
	app := filepath.Join(root, "Example.app")
	path := filepath.Join(app, "Contents", "Info.plist")
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	stamp := time.Unix(1000000000, 0)
	write := func(path, version string) {
		t.Helper()
		doc := `<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.example.app</string><key>CFBundleShortVersionString</key><string>` + version + `</string></dict></plist>`
		if err := os.WriteFile(path, []byte(doc), 0o644); err != nil {
			t.Fatal(err)
		}
		if err := os.Chtimes(path, stamp, stamp); err != nil {
			t.Fatal(err)
		}
	}
	env := &sys.Fake{HomeDir: root, RunFn: func(_ string, _ string, args ...string) ([]byte, error) { return os.ReadFile(args[len(args)-1]) }}
	write(path, "1.0.0")
	first, err := readInfo(context.Background(), env, app)
	if err != nil || first.version != "1.0.0" {
		t.Fatalf("initial metadata: %+v, %v", first, err)
	}
	write(path+".replacement", "1.0.1")
	if err := os.Rename(path+".replacement", path); err != nil {
		t.Fatal(err)
	}
	updated, err := readInfo(context.Background(), env, app)
	if err != nil || updated.version != "1.0.1" {
		t.Fatalf("replacement metadata remained stale: %+v, %v", updated, err)
	}
}

func TestBundleInfoCacheStaysBoundedUnderConcurrentUpdates(t *testing.T) {
	cache := newBundleInfoCache(32)
	var workers sync.WaitGroup
	for worker := range 8 {
		workers.Go(func() {
			for revision := range 1000 {
				key := cacheKey{path: fmt.Sprintf("/apps/%d-%d", worker, revision%64), mtime: time.Unix(int64(revision), 0), size: 100}
				cache.store(key, info{id: key.path})
				if value, ok := cache.load(key); ok && value.id != key.path {
					t.Errorf("metadata crossed app identities: %+v", value)
				}
			}
		})
	}
	workers.Wait()
	if len(cache.entries) > 32 || cache.recent.Len() > 32 {
		t.Fatal("concurrent updates exceeded the cache bound")
	}
}
