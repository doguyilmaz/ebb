package storage

import (
	"context"
	"os"
	"path/filepath"
	"testing"
)

func TestCatalogNativeFixtureKeepsProviderCandidatesSeparate(t *testing.T) {
	home, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	for _, relative := range []string{"Library/CloudStorage/Unrecognized", "Library/Mobile Documents/com~apple~CloudDocs", "Dropbox"} {
		if err := os.MkdirAll(filepath.Join(home, relative), 0700); err != nil {
			t.Fatal(err)
		}
	}
	if err := os.WriteFile(filepath.Join(home, "Library/CloudStorage/NotAFolder"), []byte("unchanged"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(filepath.Join(home, "Dropbox"), filepath.Join(home, "Library/CloudStorage/Alias")); err != nil {
		t.Fatal(err)
	}
	got, err := Discover(context.Background(), home)
	if err != nil || got.Truncated || len(got.Issues) != 0 || len(got.Folders) != 4 {
		t.Fatalf("native fixture catalog: %+v %v", got, err)
	}
	for _, folder := range got.Folders {
		if folder.Name == "Alias" {
			if folder.State != "unverified" || folder.Reason != "alias-not-followed" || folder.Observation != nil {
				t.Fatalf("alias gained an observation: %+v", folder)
			}
		} else if folder.State != "observed" || folder.Observation == nil || folder.Observation.NativeSyncRoot {
			t.Fatalf("ordinary fixture folder became a verified provider: %+v", folder)
		}
	}
}
