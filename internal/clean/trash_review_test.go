package clean

import (
	"context"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestEmptyTrashRefusesChangedReview(t *testing.T) {
	for _, change := range []string{"new top-level item", "new nested item", "edited item"} {
		t.Run(change, func(t *testing.T) {
			env, home := sandboxEnv(t)
			trash := filepath.Join(home, ".Trash")
			original := filepath.Join(trash, "project", "reference.txt")
			mkfile(t, original, 10)
			f := findingFor(trash, finding.Caution, finding.Action{Kind: "empty-trash"})
			p, err := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
			if err != nil {
				t.Fatal(err)
			}
			p.Approved = true

			changed := original
			switch change {
			case "new top-level item":
				changed = filepath.Join(trash, "new.txt")
			case "new nested item":
				changed = filepath.Join(trash, "project", "new.txt")
			}
			want := []byte("kept after the review changed")
			if err := os.WriteFile(changed, want, 0o600); err != nil {
				t.Fatal(err)
			}
			result, err := executor(env).Execute(context.Background(), p, nil)
			if err != nil || result.Done != 0 || result.Refused != 1 ||
				!strings.Contains(result.Ops[0].Error, "Trash contents changed") {
				t.Fatalf("wanted a changed-review refusal, got %+v, %v", result, err)
			}
			if got, err := os.ReadFile(changed); err != nil || string(got) != string(want) || !exists(original) {
				t.Fatalf("reviewed or changed files were lost: %q, %v", got, err)
			}
		})
	}
}

func TestEmptyTrashDoesNotRemoveAnUnreviewedEntryDuringRemoval(t *testing.T) {
	env, home := sandboxEnv(t)
	trash := filepath.Join(home, ".Trash")
	reviewed := filepath.Join(trash, "folder", "old.txt")
	mkfile(t, reviewed, 1)
	info, err := os.Lstat(trash)
	if err != nil {
		t.Fatal(err)
	}
	root, err := os.OpenRoot(trash)
	if err != nil {
		t.Fatal(err)
	}
	defer root.Close()
	var entries []trashEntry
	if _, err := inspectTrash(context.Background(), root, info, func(entry trashEntry) {
		entries = append(entries, entry)
	}); err != nil {
		t.Fatal(err)
	}
	late := filepath.Join(trash, "folder", "new.txt")
	mkfile(t, late, 2)

	if err := executor(env).removeReviewedTrashEntries(context.Background(), root, trash, trash, entries); err == nil {
		t.Fatal("the folder with a new item must be reported as remaining")
	}
	if _, err := os.Stat(reviewed); !os.IsNotExist(err) {
		t.Fatalf("expected the reviewed file to be gone, got %v", err)
	}
	if got, err := fs.ReadFile(root.FS(), "folder/new.txt"); err != nil || len(got) != 2 {
		t.Fatalf("late entry was lost: %v, %v", got, err)
	}
}

func TestEmptyTrashReviewRequiresApprovalAndReportsScope(t *testing.T) {
	env, home := sandboxEnv(t)
	trash := filepath.Join(home, ".Trash")
	mkfile(t, filepath.Join(trash, "folder", "old.txt"), 10)
	mkfile(t, filepath.Join(trash, "file.txt"), 10)
	f := findingFor(trash, finding.Regenerable, finding.Action{Kind: "empty-trash"})
	p, err := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	if err != nil || !p.NeedsApproval || len(p.Items[0].Warnings) != 1 ||
		!strings.Contains(p.Items[0].Warnings[0], "2 existing Trash items were checked") {
		t.Fatalf("unexpected review: %+v, %v", p, err)
	}

	if _, err := executor(env).Execute(context.Background(), p, nil); err != ErrNeedsApproval {
		t.Fatalf("an unapproved review must not execute: %v", err)
	}
	p.Approved = true
	result, err := executor(env).Execute(context.Background(), p, nil)
	if err != nil || result.Done != 1 {
		t.Fatalf("unchanged review failed: %+v, %v", result, err)
	}
	if entries, err := os.ReadDir(trash); err != nil || len(entries) != 0 {
		t.Fatalf("Trash did not become empty: %v, %v", entries, err)
	}
}

func TestEmptyTrashReviewKeepsUnverifiedStorage(t *testing.T) {
	for _, flag := range []tree.Flag{tree.FlagSyncRoot, tree.FlagPartial, tree.FlagMount} {
		env, home := sandboxEnv(t)
		trash := filepath.Join(home, ".Trash")
		item := filepath.Join(trash, "folder", "kept.txt")
		mkfile(t, item, 1)
		f := findingFor(trash, finding.Caution, finding.Action{Kind: "empty-trash"})
		pl := planner(env, f)
		pl.Tree = tree.New(home)
		pl.Tree.Write(func(w *tree.Writer) {
			id := w.AddDir(0, []byte(".Trash"), 0, 0)
			w.AddDir(id, []byte("folder"), 0, flag)
		})
		pl.Tree.Finish()
		p, err := pl.Plan(Request{FindingIDs: []string{f.ID}})
		if err != nil || len(p.Items) != 1 || p.Items[0].Blocked == "" || !exists(item) {
			t.Fatalf("unverified Trash contents must be kept (flag %d): %+v, %v", flag, p, err)
		}
	}
}
