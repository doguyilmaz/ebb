package dupes

import (
	"context"
	"encoding/json"
	"errors"
	"testing"
)

func TestFolderSelectionOnlyOriginalProofCanBindAndUseAnOwner(t *testing.T) {
	_, matches, paths := matchedFolder(t)
	proof, err := matches.Selection(context.Background(), matches.Snapshot().Time, []string{paths[0]}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if proof.Revalidate(context.Background()) == nil {
		t.Fatal("unowned selection became usable")
	}
	var ownerErr error
	bound, err := proof.BindOwner(func() error { return ownerErr })
	if err != nil {
		t.Fatal(err)
	}
	if err := bound.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	if bound.CheckTarget(context.Background(), paths[0]) == nil {
		t.Fatal("keeper became a removal target")
	}
	targets := bound.Targets()
	targets[0].Path, targets[0].Stamp.Ino = paths[0], 0
	if err := bound.CheckTarget(context.Background(), paths[1]); err != nil {
		t.Fatal("copied target data mutated proof", err)
	}
	if _, err := bound.BindOwner(func() error { return nil }); err == nil {
		t.Fatal("proof rebound to a different owner")
	}
	encoded, err := json.Marshal(bound)
	if err != nil {
		t.Fatal(err)
	}
	var decoded FolderSelection
	if err := json.Unmarshal(encoded, &decoded); err != nil {
		t.Fatal(err)
	}
	if _, err := decoded.BindOwner(func() error { return nil }); err == nil || decoded.Revalidate(context.Background()) == nil {
		t.Fatal("JSON manufactured native selection")
	}
	ownerErr = errors.New("test owner expired")
	if !errors.Is(bound.CheckTarget(context.Background(), paths[1]), ownerErr) {
		t.Fatal("owner expiry did not revoke target")
	}
}
