package walk

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
)

func TestDarwinDirectoryKeepsItsPlaceWhenTheSizeHintIsTooSmall(t *testing.T) {
	root := t.TempDir()
	want := make(map[string]struct{}, 1024)
	for i := range 1024 {
		name := fmt.Sprintf("deliverable-%04d.txt", i)
		if err := os.WriteFile(filepath.Join(root, name), nil, 0600); err != nil {
			t.Fatal(err)
		}
		want[name] = struct{}{}
	}
	directory, err := os.Open(root)
	if err != nil {
		t.Fatal(err)
	}
	defer directory.Close()

	if err := readDirectoryEntries(context.Background(), directory, 64, func(entry DirectoryEntry) error {
		if entry.Err != nil {
			return entry.Err
		}
		if _, ok := want[entry.Name]; !ok {
			return fmt.Errorf("unexpected or duplicate entry %q", entry.Name)
		}
		delete(want, entry.Name)
		return nil
	}); err != nil {
		t.Fatal(err)
	}
	if len(want) != 0 {
		t.Fatalf("missed %d entries after growing the buffer", len(want))
	}
}
