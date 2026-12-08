//go:build darwin && cgo

package walk

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"
)

func TestInspectionParentKeepsIdentityAliasesAndTargetBoundaries(t *testing.T) {
	root := t.TempDir()
	parent := filepath.Join(root, "Applications")
	if err := os.Mkdir(parent, 0o700); err != nil {
		t.Fatal(err)
	}
	proof, err := ReadInspectionParent(context.Background(), parent)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(parent, "unrelated"), []byte("sibling"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := proof.Revalidate(context.Background()); err != nil {
		t.Fatal("sibling invalidated parent anchor", err)
	}
	alias := filepath.Join(root, "Alias")
	if err := os.Symlink(parent, alias); err != nil {
		t.Fatal(err)
	}
	aliased, err := ReadInspectionParent(context.Background(), alias)
	if err != nil || !aliased.SameObject(proof) {
		t.Fatalf("parent alias: %v", err)
	}
	if err := aliased.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	if _, err := ReadInspectionLocation(context.Background(), alias); err == nil {
		t.Fatal("parent support relaxed selected-link refusal")
	}
	if err := os.Remove(alias); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(t.TempDir(), alias); err != nil {
		t.Fatal(err)
	}
	if err := aliased.Revalidate(context.Background()); err == nil {
		t.Fatal("retargeted parent alias retained proof")
	}
	if err := os.Rename(parent, parent+".old"); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(parent, 0o700); err != nil {
		t.Fatal(err)
	}
	if err := proof.Revalidate(context.Background()); err == nil {
		t.Fatal("replaced parent retained proof")
	}
	data, err := json.Marshal(proof)
	if err != nil {
		t.Fatal(err)
	}
	var decoded InspectionLocation
	if err := json.Unmarshal(data, &decoded); err != nil {
		t.Fatal(err)
	}
	if err := decoded.Revalidate(context.Background()); err == nil {
		t.Fatal("JSON minted a parent proof")
	}
	if _, err := ReadInspectionParent(context.Background(), filepath.Join(parent+".old", "unrelated")); err == nil {
		t.Fatal("file accepted as an absent-child parent")
	}
	if _, err := ReadInspectionParent(context.Background(), "/"); err != nil {
		t.Fatal("containing mounted root refused as parent", err)
	}
	if _, err := ReadInspectionLocation(context.Background(), "/"); err == nil {
		t.Fatal("parent support relaxed selected-mount refusal")
	}
}

func TestInspectionParentStillRefusesNativeCloudAndDatalessFlags(t *testing.T) {
	path := t.TempDir()
	real, err := filepath.EvalSymlinks(path)
	if err != nil {
		t.Fatal(err)
	}
	for _, cloud := range []bool{false, true} {
		stat := func(path string, bindVolume bool) (inspectionLocationStamp, error) {
			s, err := inspectionLocationProofStat(path, bindVolume)
			if path == real {
				if cloud {
					s.extended |= efIsSyncRoot
				} else {
					s.flags |= sfDataless
				}
			}
			return s, err
		}
		if _, err := readInspectionLocationWithPurpose(context.Background(), path, stat, true); err == nil {
			t.Fatal("parent mode relaxed cloud/dataless refusal")
		}
	}
}
