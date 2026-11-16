package server

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
)

func TestDuplicateScopeAPIRejectsAppOwnedFoldersWithoutStartingWork(t *testing.T) {
	c, home := cleanClient(t)
	for _, dir := range []string{"Library/Caches", "Tool.app/Contents", "Documents"} {
		if err := os.MkdirAll(filepath.Join(home, dir), 0700); err != nil {
			t.Fatal(err)
		}
		for _, name := range []string{"first.bin", "second.bin"} {
			if err := os.WriteFile(filepath.Join(home, dir, name), make([]byte, 1<<20), 0600); err != nil {
				t.Fatal(err)
			}
		}
	}
	if _, err := c.app.Scan(context.Background(), app.ScanOptions{Root: home, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	previous, err := c.app.FindDuplicates(context.Background(), filepath.Join(home, "Documents"), 1<<20, nil)
	if err != nil || len(previous.Groups) != 1 {
		t.Fatalf("ordinary baseline: %+v %v", previous, err)
	}
	for _, dir := range []string{"Library", "Library/Caches", "Tool.app", "Tool.app/Contents", "Documents/first.bin"} {
		for _, reference := range []string{"", filepath.Join(home, dir, "first.bin")} {
			body, _ := json.Marshal(api.DuplicatesRequest{Path: filepath.Join(home, dir), ReferencePath: reference})
			code, response := c.post("/api/v1/duplicates", "", true, string(body))
			if code != 400 {
				t.Fatalf("rejected scope started work: %d %+v", code, response)
			}
			state := c.app.Duplicates()
			if state.Running || state.Progress != nil || state.Result == nil || !state.Result.Time.Equal(previous.Time) {
				t.Fatalf("rejection changed prior search: %+v", state)
			}
		}
	}
	// Failed admission must release the work lease and preserve normal search.
	if _, err := c.app.FindDuplicates(context.Background(), filepath.Join(home, "Documents"), 1<<20, nil); err != nil {
		t.Fatal(err)
	}
}
