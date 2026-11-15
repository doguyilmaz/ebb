package apps

import (
	"context"
	"os"
	"path/filepath"
	"testing"
)

func TestProcessIdentitySupportsFlatBundlesWithoutGrantingRemovalCandidates(t *testing.T) {
	root := t.TempDir()
	path := catalogueBundle(t, root, "Flat.app", "org.example.Flat")
	if err := os.Rename(filepath.Join(path, "Contents/Info.plist"), filepath.Join(path, "Info.plist")); err != nil {
		t.Fatal(err)
	}
	if err := os.Remove(filepath.Join(path, "Contents")); err != nil {
		t.Fatal(err)
	}
	id, err := readProcessBundleIdentifier(context.Background(), path, nil)
	if err != nil || id != "org.example.Flat" {
		t.Fatalf("flat process identity: %s %v", id, err)
	}
	if _, err := ReadBundle(context.Background(), path); err == nil {
		t.Fatal("flat process identity became a Mac removal bundle")
	}
	catalogue, err := (CatalogueSource{Directories: []string{root}}).Read(context.Background())
	if err != nil || catalogue.Complete || len(catalogue.Bundles) != 0 {
		t.Fatal("process-only layout entered the owned installed catalogue")
	}
	if _, err := readProcessBundleIdentifier(context.Background(), path, func(int64) bool { return false }); err == nil {
		t.Fatal("process metadata read exceeded its byte budget")
	}
}
