package clean

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/volume"
)

func duplicatePlanner(t *testing.T) (*Planner, *sys.Fake, []string) {
	t.Helper()
	env, home := sandboxEnv(t)
	paths := []string{filepath.Join(home, "w", "a"), filepath.Join(home, "w", "b"), filepath.Join(home, "w", "c")}
	for _, path := range paths {
		mkfile(t, path, 1<<20)
	}
	pl := planner(env)
	pl.Tree = scanTree(t, home)
	result, err := dupes.Find(context.Background(), pl.Tree, volume.Firmlinks{}, pl.Tree.Root(), 1<<20, nil)
	if err != nil {
		t.Fatal(err)
	}
	if len(result.Groups) != 1 || len(result.Groups[0].Copies) != 3 {
		t.Fatal("duplicate fixture did not produce one three-copy group")
	}
	pl.DuplicateResult = &result
	return pl, env, paths
}

func duplicateRequest(pl *Planner, keep string) Request {
	return Request{Source: "ui", Duplicates: &DuplicateSelection{ResultTime: pl.DuplicateResult.Time, KeepPaths: []string{keep}}}
}

func editKeepingSizeAndMtime(t *testing.T, path string) {
	t.Helper()
	before, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	f, err := os.OpenFile(path, os.O_WRONLY, 0)
	if err != nil {
		t.Fatal(err)
	}
	_, err = f.WriteAt([]byte{1, 2, 3}, 0)
	closeErr := f.Close()
	if err != nil || closeErr != nil {
		t.Fatalf("edit: %v %v", err, closeErr)
	}
	if err := os.Chtimes(path, before.ModTime(), before.ModTime()); err != nil {
		t.Fatal(err)
	}
	after, err := os.Stat(path)
	if err != nil || !os.SameFile(before, after) || before.Size() != after.Size() || !before.ModTime().Equal(after.ModTime()) {
		t.Fatal("edit did not retain inode, size and modification time")
	}
}

func TestDuplicatePlanDerivesOnlyExtraCopiesAndRequiresApproval(t *testing.T) {
	pl, env, paths := duplicatePlanner(t)
	plan, err := pl.Plan(duplicateRequest(pl, paths[1]))
	if err != nil {
		t.Fatal(err)
	}
	if !plan.NeedsApproval || len(plan.Items) != 2 {
		t.Fatalf("unexpected duplicate plan: %+v", plan)
	}
	if !slices.Equal(plan.DuplicateKeepPaths, []string{paths[1]}) {
		t.Fatalf("retained copies in review: %v", plan.DuplicateKeepPaths)
	}
	for _, it := range plan.Items {
		if it.Path == paths[1] || it.Action.Kind != "trash" || it.duplicate == nil {
			t.Fatalf("not a guarded extra copy: %+v", it)
		}
	}
	ex := executor(env)
	if _, err := ex.Execute(context.Background(), plan, nil); !errors.Is(err, ErrNeedsApproval) {
		t.Fatalf("approval was bypassed: %v", err)
	}
	plan.Approved = true
	result, err := ex.Execute(context.Background(), plan, nil)
	if err != nil || result.Done != 2 || !exists(paths[1]) {
		t.Fatalf("duplicate cleanup: %+v %v", result, err)
	}
	for _, op := range result.Ops {
		if err := Undo(env, ex.Log, op.ID); err != nil {
			t.Fatal(err)
		}
	}
	for _, path := range paths {
		data, err := os.ReadFile(path)
		if err != nil || len(data) != 1<<20 || slices.ContainsFunc(data, func(b byte) bool { return b != 0 }) {
			t.Fatalf("copy not restored intact: %s, %v", path, err)
		}
	}
}

func TestDuplicatePlanRejectsChangedTargetOrKeepBeforeReview(t *testing.T) {
	for _, which := range []int{0, 1} {
		t.Run([]string{"extra", "keep"}[which], func(t *testing.T) {
			pl, _, paths := duplicatePlanner(t)
			editKeepingSizeAndMtime(t, paths[which])
			if _, err := pl.Plan(duplicateRequest(pl, paths[1])); !errors.Is(err, ErrDuplicateResultChanged) {
				t.Fatalf("stale duplicate accepted: %v", err)
			}
			for _, path := range paths {
				if !exists(path) {
					t.Fatal("planning changed a file")
				}
			}
		})
	}
}

func TestExplicitDuplicateReviewLeavesUnselectedCopyInPlace(t *testing.T) {
	pl, env, paths := duplicatePlanner(t)
	request := Request{Source: "ui", Duplicates: &DuplicateSelection{
		ResultTime: pl.DuplicateResult.Time,
		CopyGroups: &[]dupes.ReviewMatch{{KeepPath: paths[0], TargetPaths: []string{paths[2]}}},
	}}
	plan, err := pl.Plan(request)
	if err != nil || len(plan.Items) != 1 || plan.Items[0].Path != paths[2] || !plan.NeedsApproval ||
		plan.Items[0].DuplicateKeeperPath != paths[0] || !slices.Equal(plan.DuplicateKeepPaths, paths[:2]) {
		t.Fatalf("selected target review: %+v %v", plan, err)
	}
	plan.Approved = true
	ex := executor(env)
	result, err := ex.Execute(context.Background(), plan, nil)
	if err != nil || result.Done != 1 || len(result.Ops) != 1 || !exists(paths[0]) || !exists(paths[1]) || exists(paths[2]) {
		t.Fatalf("selected target execution: %+v %v", result, err)
	}
	record := result.Ops[0].DuplicateReview
	locations, err := ex.Log.DuplicateReviewLocations(plan.ID)
	if err != nil || locations.PlanID != plan.ID || !slices.Equal(locations.Paths, paths[:2]) ||
		record == nil || record.KeptCount != 2 || !record.LocationsSaved {
		t.Fatalf("recorded duplicate scope: %+v %+v %v", record, locations, err)
	}
	if err := Undo(env, ex.Log, result.Ops[0].ID); err != nil {
		t.Fatal(err)
	}
	history, err := ex.Log.List(0)
	if err != nil || len(history) != 2 || history[0].Action != "undo" ||
		history[0].DuplicateReview == nil || *history[0].DuplicateReview != *record {
		t.Fatalf("Undo lost the original review scope: %+v %v", history, err)
	}
	for _, path := range paths {
		if data, err := os.ReadFile(path); err != nil || len(data) != 1<<20 || slices.ContainsFunc(data, func(b byte) bool { return b != 0 }) {
			t.Fatalf("copy not preserved byte for byte: %s %v", path, err)
		}
	}
}

func TestDuplicateApprovalChecksOnlyTheKeeperAndSelectedExtras(t *testing.T) {
	pl, _, paths := duplicatePlanner(t)
	plan, err := pl.Plan(Request{Source: "ui", Duplicates: &DuplicateSelection{
		ResultTime: pl.DuplicateResult.Time,
		CopyGroups: &[]dupes.ReviewMatch{{KeepPath: paths[0], TargetPaths: []string{paths[2]}}},
	}})
	if err != nil {
		t.Fatal(err)
	}
	editKeepingSizeAndMtime(t, paths[1])
	if err := plan.CheckDuplicateFiles(t.Context(), pl.Links); err != nil {
		t.Fatalf("editing an unchecked copy invalidated the selected pair: %v", err)
	}
	editKeepingSizeAndMtime(t, paths[2])
	if err := plan.CheckDuplicateFiles(t.Context(), pl.Links); !errors.Is(err, ErrDuplicateResultChanged) {
		t.Fatalf("editing the selected copy did not invalidate approval: %v", err)
	}
}

func TestPartialDuplicateReviewKeepsItsOriginalRecordedScope(t *testing.T) {
	pl, env, paths := duplicatePlanner(t)
	plan, err := pl.Plan(duplicateRequest(pl, paths[0]))
	if err != nil {
		t.Fatal(err)
	}
	plan.Approved = true
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	ex := executor(env)
	result, err := ex.Execute(ctx, plan, func(event Event) {
		if event.State == "done" {
			cancel()
		}
	})
	if !errors.Is(err, context.Canceled) || result.Done != 1 || result.Unprocessed != 1 || len(result.Ops) != 1 {
		t.Fatalf("partial review: %+v %v", result, err)
	}
	locations, err := ex.Log.DuplicateReviewLocations(plan.ID)
	if err != nil || !slices.Equal(locations.Paths, paths[:1]) || !exists(paths[0]) {
		t.Fatalf("partial result changed the reviewed locations: %+v %v", locations, err)
	}
}

func TestOptionalDuplicateLocationWriteFailureStillRecordsTheTrashAction(t *testing.T) {
	pl, env, paths := duplicatePlanner(t)
	plan, err := pl.Plan(duplicateRequest(pl, paths[0]))
	if err != nil {
		t.Fatal(err)
	}
	plan.Approved = true
	ex := executor(env)
	blocked, err := ex.Log.duplicateReviewPath(plan.ID)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(blocked, 0o700); err != nil {
		t.Fatal(err)
	}
	result, err := ex.Execute(t.Context(), plan, nil)
	if err != nil || result.Done != 2 || len(result.Ops) != 2 || !exists(paths[0]) {
		t.Fatalf("optional record changed cleanup: %+v %v", result, err)
	}
	for _, op := range result.Ops {
		if op.DuplicateReview == nil || op.DuplicateReview.KeptCount != 1 || op.DuplicateReview.LocationsSaved {
			t.Fatalf("history misreported the optional write: %+v", op)
		}
	}
}

func TestDuplicateExecutionRefusesEditedCopyAfterReview(t *testing.T) {
	pl, env, paths := duplicatePlanner(t)
	plan, err := pl.Plan(duplicateRequest(pl, paths[1]))
	if err != nil {
		t.Fatal(err)
	}
	plan.Approved = true
	editKeepingSizeAndMtime(t, paths[0])
	result, err := executor(env).Execute(context.Background(), plan, nil)
	if err != nil || result.Refused != 1 || result.Done != 1 || !exists(paths[0]) || !exists(paths[1]) {
		t.Fatalf("changed copy not retained: %+v %v", result, err)
	}
}

func TestDuplicateExecutionKeepsEveryExtraWhenTheKeptFileChangesOrDisappears(t *testing.T) {
	for _, missing := range []bool{false, true} {
		t.Run(map[bool]string{false: "edited", true: "missing"}[missing], func(t *testing.T) {
			pl, env, paths := duplicatePlanner(t)
			plan, err := pl.Plan(duplicateRequest(pl, paths[1]))
			if err != nil {
				t.Fatal(err)
			}
			plan.Approved = true
			if missing {
				if err := os.Remove(paths[1]); err != nil {
					t.Fatal(err)
				}
			} else {
				editKeepingSizeAndMtime(t, paths[1])
			}
			result, err := executor(env).Execute(context.Background(), plan, nil)
			if err != nil || result.Refused != 2 || result.Done != 0 || !exists(paths[0]) || !exists(paths[2]) {
				t.Fatalf("extras removed without their kept copy: %+v %v", result, err)
			}
		})
	}
}

func TestDuplicateSelectionRejectsAmbiguityLegacyResultsAndMixedRequests(t *testing.T) {
	pl, _, paths := duplicatePlanner(t)
	req := duplicateRequest(pl, paths[1])
	req.Duplicates.KeepPaths = append(req.Duplicates.KeepPaths, paths[2])
	if _, err := pl.Plan(req); err == nil {
		t.Fatal("two kept choices for one group were accepted")
	}
	req = duplicateRequest(pl, paths[1])
	req.Paths = []string{paths[1]}
	if _, err := pl.Plan(req); err == nil {
		t.Fatal("kept copy also accepted as a generic removal path")
	}
	req = duplicateRequest(pl, paths[1])
	req.Duplicates.ResultTime = req.Duplicates.ResultTime.Add(-time.Second)
	if _, err := pl.Plan(req); !errors.Is(err, ErrDuplicateResultChanged) {
		t.Fatalf("another search was accepted: %v", err)
	}
	pl.DuplicateResult.Verification = ""
	if _, err := pl.Plan(duplicateRequest(pl, paths[1])); !errors.Is(err, ErrDuplicateResultChanged) {
		t.Fatalf("legacy unverified result was accepted: %v", err)
	}
	pl.DuplicateResult.Verification = dupes.OwnedFolderVerification
	if _, err := pl.Plan(duplicateRequest(pl, paths[1])); !errors.Is(err, ErrDuplicateResultChanged) {
		t.Fatalf("private folder display report bypassed its live owner: %v", err)
	}
	if _, err := pl.Plan(Request{Paths: []string{paths[0]}, Source: "ui"}); err != nil {
		t.Fatalf("explicit manual path selection regressed: %v", err)
	}
}

func TestDuplicateReviewSubsetDoesNotIncludeHiddenGroups(t *testing.T) {
	pl, _, paths := duplicatePlanner(t)
	home := filepath.Dir(filepath.Dir(paths[0]))
	hidden := []string{filepath.Join(home, "pdf", "first.pdf"), filepath.Join(home, "pdf", "second.pdf")}
	for _, path := range hidden {
		mkfile(t, path, 2<<20)
	}
	pl.Tree = scanTree(t, home)
	result, err := dupes.Find(context.Background(), pl.Tree, volume.Firmlinks{}, pl.Tree.Root(), 1<<20, nil)
	if err != nil || len(result.Groups) != 2 {
		t.Fatalf("two-group fixture: %v, %d groups", err, len(result.Groups))
	}
	pl.DuplicateResult = &result
	// A hidden, edited group must not be reviewed or accidentally pulled into
	// a single-match request. The selected group still gets full stamp checks.
	editKeepingSizeAndMtime(t, hidden[0])
	plan, err := pl.Plan(duplicateRequest(pl, paths[1]))
	if err != nil || len(plan.Items) != 2 || !plan.NeedsApproval {
		t.Fatalf("scoped review: %+v, %v", plan, err)
	}
	for _, item := range plan.Items {
		if !slices.Contains([]string{paths[0], paths[2]}, item.Path) {
			t.Fatalf("unselected file entered review: %s", item.Path)
		}
	}
	for _, path := range append(paths, hidden...) {
		if !exists(path) {
			t.Fatalf("review changed a file: %s", path)
		}
	}
	req := duplicateRequest(pl, paths[1])
	req.Duplicates.KeepPaths = nil
	if _, err := pl.Plan(req); !errors.Is(err, ErrEmptyPlan) {
		t.Fatalf("empty filtered view widened to all groups: %v", err)
	}
}
