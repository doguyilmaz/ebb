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
	"github.com/doguyilmaz/ebb/internal/volume"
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
			outcome := result.Ops[0].TrashOutcome
			if outcome == nil || outcome.Unprocessed != 1 || outcome.Removed != 0 ||
				outcome.Entries[0].Name != "project" || outcome.Entries[0].State != trashUnprocessed {
				t.Fatalf("changed review should leave its recorded entries unprocessed: %+v", outcome)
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

	outcome := newTrashOutcome(Item{Action: finding.Action{Kind: "empty-trash"}, TrashContents: []TrashReviewEntry{{Name: "folder", Folder: true}}})
	if err := executor(env).removeReviewedTrashEntries(context.Background(), root, trash, trash, entries, nil, outcome); err == nil {
		t.Fatal("the folder with a new item must be reported as remaining")
	}
	outcome.tally()
	if outcome.Incomplete != 1 || outcome.Entries[0].RemovedWithin != 1 || outcome.RemovedWithin != 1 || outcome.Removed != 0 {
		t.Fatalf("the removed descendant and remaining folder should both be reported: %+v", outcome)
	}
	if _, err := os.Stat(reviewed); !os.IsNotExist(err) {
		t.Fatalf("expected the reviewed file to be gone, got %v", err)
	}
	if got, err := fs.ReadFile(root.FS(), "folder/new.txt"); err != nil || len(got) != 2 {
		t.Fatalf("late entry was lost: %v, %v", got, err)
	}
}

func TestEmptyTrashReviewNamesBranchesAndKeepsReviewedProtection(t *testing.T) {
	env, home := sandboxEnv(t)
	trash := filepath.Join(home, ".Trash")
	kept := filepath.Join(trash, "Archive", "Protected.txt")
	removed := filepath.Join(trash, "Draft.txt")
	mkfile(t, kept, 9)
	mkfile(t, removed, 5)
	f := findingFor(trash, finding.Caution, finding.Action{Kind: "empty-trash"})
	pl := planner(env, f)
	pl.Protect = []string{"~/.Trash/*/Protected.txt"}
	p, err := pl.Plan(Request{FindingIDs: []string{f.ID}})
	if err != nil {
		t.Fatal(err)
	}
	item := p.Items[0]
	if len(item.TrashContents) != 2 || item.TrashContents[0].Name != "Archive" || !item.TrashContents[0].Folder ||
		!strings.Contains(item.TrashContents[0].KeptReason, "Protected.txt") ||
		item.TrashContents[1] != (TrashReviewEntry{Name: "Draft.txt"}) || item.Blocked != "" {
		t.Fatalf("unexpected review scope: %+v", item)
	}
	p.Approved = true
	// The protection configuration changed after review. The branch that
	// appeared as kept in this plan must still stay in the Trash.
	result, err := executor(env).Execute(context.Background(), p, nil)
	if err != nil || result.Done != 0 || !exists(kept) || exists(removed) {
		t.Fatalf("execution disagreed with the reviewed scope: %+v, %v", result, err)
	}
	outcome := result.Ops[0].TrashOutcome
	if outcome == nil || outcome.Kept != 1 || outcome.Removed != 1 ||
		outcome.Entries[0].State != trashKept || outcome.Entries[1].State != trashRemoved {
		t.Fatalf("incorrect receipt: %+v", outcome)
	}
	page, err := executor(env).Log.Page(context.Background(), "", 1)
	if err != nil || len(page.Ops) != 1 || page.Ops[0].TrashOutcome == nil || page.Ops[0].TrashOutcome.Kept != 1 {
		t.Fatalf("saved receipt lost its detail: %+v %v", page, err)
	}

	p, err = pl.Plan(Request{FindingIDs: []string{f.ID}})
	if err != nil || len(p.Items[0].TrashContents) != 1 || p.Items[0].Blocked == "" || p.Bytes != 0 {
		t.Fatalf("fully protected Trash should have no runnable action: %+v, %v", p, err)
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

func TestEmptyTrashReviewThroughDataVolumeUsesDisplayedGuardPath(t *testing.T) {
	env, home := sandboxEnv(t)
	displayHome, err := filepath.EvalSymlinks(home)
	if err != nil {
		t.Fatal(err)
	}
	trash := filepath.Join(displayHome, ".Trash")
	mkfile(t, filepath.Join(trash, "Draft.txt"), 10)
	links := volume.LoadFirmlinks("/usr/share/firmlinks", dataVolume)
	realTrash := links.Real(trash)
	displayed, displayErr := os.Lstat(trash)
	physical, physicalErr := os.Lstat(realTrash)
	if realTrash == trash || displayErr != nil || physicalErr != nil || !os.SameFile(displayed, physical) {
		t.Skip("fixture does not have a native data-volume alias")
	}
	f := findingFor(trash, finding.Caution, finding.Action{Kind: "empty-trash"})
	pl := planner(env, f)
	pl.Roots = []string{displayHome}
	pl.Links = links
	p, err := pl.Plan(Request{FindingIDs: []string{f.ID}})
	if err != nil || p.Items[0].Blocked != "" || len(p.Items[0].TrashContents) != 1 || p.Items[0].TrashContents[0].KeptReason != "" {
		t.Fatalf("guard should use the displayed path of the data-volume Trash: %+v, %v", p, err)
	}
}
