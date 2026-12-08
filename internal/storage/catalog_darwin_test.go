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

func TestCatalogNativeAliasAncestorDoesNotInventFolders(t *testing.T) {
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	home := filepath.Join(root, "real-home")
	if err := os.Mkdir(home, 0700); err != nil {
		t.Fatal(err)
	}
	alias := filepath.Join(root, "alias-home")
	if err := os.Symlink(home, alias); err != nil {
		t.Fatal(err)
	}
	got, err := Discover(context.Background(), alias)
	if err != nil || len(got.Folders) != 0 || len(got.Issues) != 8 {
		t.Fatalf("unobserved alias descendants became folders: %+v %v", got, err)
	}
	for _, issue := range got.Issues {
		if issue.Reason != "alias-not-followed" {
			t.Fatalf("native alias refusal was lost: %+v", issue)
		}
	}
	entries, err := os.ReadDir(home)
	if err != nil || len(entries) != 0 {
		t.Fatalf("discovery changed fixture contents: %v %v", entries, err)
	}
}
