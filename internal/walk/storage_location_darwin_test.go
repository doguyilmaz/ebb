package walk

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"syscall"
	"testing"
)

func TestStorageObservationRejectsAliasesAndTracksReplacement(t *testing.T) {
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(root, "Folder")
	if err := os.Mkdir(path, 0700); err != nil {
		t.Fatal(err)
	}
	before, err := ObserveStorageFolder(context.Background(), path)
	if err != nil || before.Device == 0 || before.Inode == 0 || before.SyncRoot || before.Dataless {
		t.Fatalf("native observation %+v %v", before, err)
	}
	alias := filepath.Join(root, "Alias")
	if err := os.Symlink(path, alias); err != nil {
		t.Fatal(err)
	}
	if _, err := ObserveStorageFolder(context.Background(), alias); !errors.Is(err, syscall.ELOOP) {
		t.Fatalf("alias followed: %v", err)
	}
	child := filepath.Join(path, "Child")
	if err := os.Mkdir(child, 0700); err != nil {
		t.Fatal(err)
	}
	if _, err := ObserveStorageFolder(context.Background(), filepath.Join(alias, "Child")); !errors.Is(err, syscall.ELOOP) {
		t.Fatalf("ancestor alias followed: %v", err)
	}
	if err := os.Rename(path, path+".old"); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(path, 0700); err != nil {
		t.Fatal(err)
	}
	after, err := ObserveStorageFolder(context.Background(), path)
	if err != nil || before == after {
		t.Fatalf("replacement kept observation: %+v %v", after, err)
	}
	if err := os.Remove(path); err != nil {
		t.Fatal(err)
	}
	if _, err := ObserveStorageFolder(context.Background(), path); !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("disappearance not reported: %v", err)
	}
}

func TestStorageDiscoveryIsBoundedAndDoesNotDescend(t *testing.T) {
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	for i := 0; i < 100; i++ {
		if err := os.MkdirAll(filepath.Join(root, fmt.Sprintf("Provider%d", i), "NotEnumerated"), 0700); err != nil {
			t.Fatal(err)
		}
	}
	for i := 0; i < 20; i++ {
		names, truncated, err := StorageFolderNames(context.Background(), root, 7)
		if err != nil || len(names) != 7 || !truncated {
			t.Fatalf("bound: %v %v %v", names, truncated, err)
		}
		for _, name := range names {
			if filepath.Base(name) != name || name == "NotEnumerated" {
				t.Fatalf("descended: %q", name)
			}
		}
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, _, err := StorageFolderNames(ctx, root, 7); !errors.Is(err, context.Canceled) {
		t.Fatal(err)
	}
	for _, limit := range []int{0, -1, 257} {
		if _, _, err := StorageFolderNames(context.Background(), root, limit); !errors.Is(err, os.ErrInvalid) {
			t.Fatal(err)
		}
	}
}

func TestStorageDiscoveryRefusesPlaceholderSyncRootAndUnknownContainer(t *testing.T) {
	for _, tc := range []struct {
		name  string
		value StorageFolder
		err   error
	}{
		{"placeholder", StorageFolder{Dataless: true}, nil},
		{"sync-root", StorageFolder{SyncRoot: true}, nil},
		{"unknown", StorageFolder{}, ErrStorageMetadataUnavailable},
	} {
		t.Run(tc.name, func(t *testing.T) {
			// This path does not exist. Returning the metadata refusal instead of
			// ENOENT establishes that no directory open was attempted afterwards.
			path := filepath.Join(t.TempDir(), "MustNotOpen")
			calls := 0
			names, truncated, err := storageFolderNamesObserved(context.Background(), path, 7,
				func(context.Context, string) (StorageFolder, error) { calls++; return tc.value, tc.err })
			if !errors.Is(err, ErrStorageMetadataUnavailable) || names != nil || truncated || calls != 1 {
				t.Fatalf("unsafe container admitted: %v %v %v calls=%d", names, truncated, err, calls)
			}
		})
	}
}

func TestStorageDiscoveryDiscardsReplacedContainer(t *testing.T) {
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(root, "Container")
	if err := os.MkdirAll(filepath.Join(path, "OldChild"), 0700); err != nil {
		t.Fatal(err)
	}
	calls := 0
	names, truncated, err := storageFolderNamesObserved(context.Background(), path, 7,
		func(ctx context.Context, path string) (StorageFolder, error) {
			calls++
			if calls == 2 {
				if err := os.Rename(path, path+".old"); err != nil {
					t.Fatal(err)
				}
				if err := os.Mkdir(path, 0700); err != nil {
					t.Fatal(err)
				}
			}
			return ObserveStorageFolder(ctx, path)
		})
	if !errors.Is(err, ErrStorageMetadataUnavailable) || names != nil || truncated || calls != 2 {
		t.Fatalf("stale names escaped: %v %v %v calls=%d", names, truncated, err, calls)
	}
}
