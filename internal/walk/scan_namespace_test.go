package walk

import (
	"bytes"
	"context"
	"errors"
	"path/filepath"
	"slices"
	"syscall"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestSelectedSubfolderRetainsSyncProtectionInSavedTree(t *testing.T) {
	provider := filepath.Join(t.TempDir(), "Synced")
	root := filepath.Join(provider, "Projects", "Selected")
	tr := tree.New(root)
	s := newSession(context.Background(), Options{}, tr, root, root)
	var calls []string
	observe := func(path string) (inspectionLocationStamp, error) {
		calls = append(calls, path)
		if path == provider {
			return inspectionLocationStamp{extended: efIsSyncRoot}, nil
		}
		return inspectionLocationStamp{}, nil
	}
	if err := s.recordSyncAncestors(observe); err != nil {
		t.Fatal(err)
	}
	if !s.storageBoundary || !slices.Equal(calls, []string{root, filepath.Dir(root), provider}) {
		t.Fatalf("boundary=%v, visited=%v", s.storageBoundary, calls)
	}
	var child tree.ID
	tr.Write(func(w *tree.Writer) { child = w.AddDir(tr.Root(), []byte("Delivered"), 0, 0) })
	tr.Finish()
	var saved bytes.Buffer
	if err := tr.Save(&saved); err != nil {
		t.Fatal(err)
	}
	loaded, err := tree.Load(&saved)
	if err != nil || !loaded.FlagAbove(child, tree.FlagSyncRoot) {
		t.Fatalf("saved child lost its enclosing sync root: %v", err)
	}
	refresh := newSession(context.Background(), Options{}, loaded, root, root)
	refresh.update = true
	if err := refresh.recordSyncAncestors(func(string) (inspectionLocationStamp, error) {
		t.Fatal("a saved native sync boundary must survive refresh")
		return inspectionLocationStamp{}, nil
	}); err != nil {
		t.Fatal(err)
	}
	if !refresh.storageBoundary {
		t.Fatal("the refreshed scan became eligible for a clean-storage baseline")
	}
	previous := tree.New(root)
	update := newSession(context.Background(), Options{}, previous, root, root)
	update.update = true
	if err := update.recordSyncAncestors(observe); !errors.Is(err, ErrBoundUpdateNeedsFull) || previous.FlagAbove(previous.Root(), tree.FlagSyncRoot) {
		t.Fatalf("new sync evidence must restart without mutating the published tree: %v", err)
	}
}

func TestScanNamespaceKeepsDisplayedSyncAncestorWithoutCrossingAMount(t *testing.T) {
	base := t.TempDir()
	provider := filepath.Join(base, "Synced")
	root := filepath.Join(provider, "Alias", "Selected")
	resolved := filepath.Join(base, "Local", "Selected")
	observe := func(path string) (inspectionLocationStamp, error) {
		switch path {
		case root, filepath.Dir(root):
			return inspectionLocationStamp{}, syscall.ELOOP
		case provider:
			return inspectionLocationStamp{extended: efIsSyncRoot}, nil
		default:
			return inspectionLocationStamp{}, nil
		}
	}
	aliased := newSession(context.Background(), Options{}, tree.New(root), root, resolved)
	if err := aliased.recordSyncAncestors(observe); err != nil {
		t.Fatal(err)
	}
	if !aliased.storageBoundary || !aliased.t.FlagAbove(aliased.t.Root(), tree.FlagSyncRoot) {
		t.Fatal("the selected path lost the observed sync boundary above its alias")
	}

	mount := filepath.Join(provider, "Independent mount")
	selected := filepath.Join(mount, "Selected")
	if hasSyncAncestor(context.Background(), selected, func(path string) (inspectionLocationStamp, error) {
		if path == mount {
			return inspectionLocationStamp{mount: true}, nil
		}
		if path != selected {
			t.Fatalf("crossed the mount into %s", path)
		}
		return inspectionLocationStamp{}, nil
	}) {
		t.Fatal("a separately mounted scan inherited the host directory's protection")
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if hasSyncAncestor(ctx, selected, func(string) (inspectionLocationStamp, error) {
		t.Fatal("cancelled scan still opened an ancestor")
		return inspectionLocationStamp{}, nil
	}) {
		t.Fatal("cancellation produced positive evidence")
	}
}
