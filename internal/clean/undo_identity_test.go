package clean

import (
	"context"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
)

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
