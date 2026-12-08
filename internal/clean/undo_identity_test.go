package clean

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
)

func TestUndoWaitsForOriginalContainingDirectory(t *testing.T) {
	env, home := sandboxEnv(t)
	parent := filepath.Join(home, "Projects")
	path := filepath.Join(parent, "archive.bin")
	mkfile(t, path, 1024)
	original, err := os.Lstat(path)
	if err != nil {
		t.Fatal(err)
	}
	f := findingFor(path, finding.Caution, finding.Action{Kind: "trash"})
	plan, err := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	if err != nil {
		t.Fatal(err)
	}
	plan.Approved = true
	ex := executor(env)
	result, err := ex.Execute(context.Background(), plan, nil)
	if err != nil || result.Done != 1 || result.Ops[0].RestoreParentIdentity == "" {
		t.Fatalf("original folder was not recorded with the Trash item: %+v %v", result, err)
	}
	receipt := result.Ops[0]
	held := parent + " moved"
	if err := os.Rename(parent, held); err != nil {
		t.Fatal(err)
	}
	if err := Undo(env, ex.Log, receipt.ID); !errors.Is(err, errRestoreParentUnavailable) || exists(parent) {
		t.Fatalf("Undo should wait without recreating the moved folder: %v", err)
	}
	if err := os.Mkdir(parent, 0o700); err != nil {
		t.Fatal(err)
	}
	if err := Undo(env, ex.Log, receipt.ID); !errors.Is(err, errRestoreParentUnavailable) || exists(path) {
		t.Fatalf("Undo should wait with a different folder at the same path: %v", err)
	}
	ops, err := ex.Log.List(0)
	if err != nil || len(ops) != 1 || !exists(receipt.TrashURL) {
		t.Fatalf("refused restores changed the receipt or Trash item: %+v %v", ops, err)
	}
	if err := os.Remove(parent); err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(held, parent); err != nil {
		t.Fatal(err)
	}
	if err := Undo(env, ex.Log, receipt.ID); err != nil {
		t.Fatal(err)
	}
	current, err := os.Lstat(path)
	if err != nil || !os.SameFile(original, current) || exists(receipt.TrashURL) {
		t.Fatalf("returning the original folder should allow restoring the exact item: %v", err)
	}
}

func TestUndoDoesNotRestoreANewItemThatReusedATrashName(t *testing.T) {
	env, home := sandboxEnv(t)
	original := filepath.Join(home, "w", "app-data.db")
	mkfile(t, original, 1024)
	f := findingFor(original, finding.Caution, finding.Action{Kind: "trash"})
	p, err := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	if err != nil {
		t.Fatal(err)
	}
	p.Approved = true
	ex := executor(env)
	res, err := ex.Execute(context.Background(), p, nil)
	if err != nil || res.Done != 1 {
		t.Fatalf("trash: %+v %v", res, err)
	}
	op := res.Ops[0]
	// Keep the original inode alive under a private fixture name, then put a
	// different object at the old Trash name. No user Trash is involved.
	held := filepath.Join(home, "old-trash-item")
	if err := os.Rename(op.TrashURL, held); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(op.TrashURL, []byte("unrelated newer data"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := Undo(env, ex.Log, op.ID); err == nil {
		t.Error("old receipt restored an unrelated replacement")
	}
	if exists(original) {
		t.Error("replacement was moved into the original application data path")
	}
	if !exists(op.TrashURL) {
		t.Error("replacement was removed from Trash")
	}
}

func TestLegacyReceiptRequiresManualRestore(t *testing.T) {
	env, home := sandboxEnv(t)
	trash := filepath.Join(home, ".Trash", "legacy")
	mkfile(t, trash, 1024)
	log := OpenOpLog(filepath.Join(home, "state"))
	op := Op{ID: "legacy", Path: filepath.Join(home, "original"), Action: "trash", Result: "done", TrashURL: trash}
	if err := log.Append(op); err != nil {
		t.Fatal(err)
	}
	if err := Undo(env, log, op.ID); err == nil {
		t.Fatal("legacy receipt authorized an unverified restore")
	}
	if !exists(trash) || exists(op.Path) {
		t.Fatal("legacy receipt changed files")
	}
}

func TestTrashIdentityOnlyReceiptUsesAnExistingDestination(t *testing.T) {
	env, home := sandboxEnv(t)
	trash := filepath.Join(home, ".Trash", "previous-build")
	mkfile(t, trash, 1024)
	identity, err := trashIdentity(trash)
	if err != nil {
		t.Fatal(err)
	}
	log := OpenOpLog(filepath.Join(home, "state"))
	path := filepath.Join(home, "Projects", "previous-build")
	op := Op{ID: "previous", Path: path, Action: "trash", Result: "done", TrashURL: trash, TrashIdentity: identity}
	if err := log.Append(op); err != nil {
		t.Fatal(err)
	}
	if err := Undo(env, log, op.ID); !errors.Is(err, errRestoreParentUnavailable) || exists(filepath.Dir(path)) {
		t.Fatalf("an older receipt must not create a missing destination: %v", err)
	}
	if err := os.Mkdir(filepath.Dir(path), 0o700); err != nil {
		t.Fatal(err)
	}
	if err := Undo(env, log, op.ID); err != nil || !exists(path) || exists(trash) {
		t.Fatalf("an older receipt still supports Put back to an available folder: %v", err)
	}
}

func TestMoveNeverReplacesAnExistingDestination(t *testing.T) {
	for _, directory := range []bool{false, true} {
		t.Run(map[bool]string{false: "file", true: "directory"}[directory], func(t *testing.T) {
			dir := t.TempDir()
			from, to := filepath.Join(dir, "from"), filepath.Join(dir, "to")
			if directory {
				if err := os.Mkdir(from, 0700); err != nil {
					t.Fatal(err)
				}
				if err := os.Mkdir(to, 0700); err != nil {
					t.Fatal(err)
				}
			} else {
				mkfile(t, from, 2048)
				mkfile(t, to, 1024)
			}
			original, err := os.Lstat(to)
			if err != nil {
				t.Fatal(err)
			}
			if err := renameNoReplace(from, to); !os.IsExist(err) {
				t.Fatalf("must refuse collision: %v", err)
			}
			after, err := os.Lstat(to)
			if err != nil || !os.SameFile(original, after) || !exists(from) {
				t.Fatal("collision changed either object")
			}
		})
	}
}
