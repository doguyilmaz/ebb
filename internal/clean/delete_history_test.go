package clean

import (
	"context"
	"os"
	"path/filepath"
	"slices"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
)

func TestInterruptedDeletionRecordsTheExactRemainingLocation(t *testing.T) {
	for _, scenario := range []string{"staged", "original", "gone", "receipt saved"} {
		t.Run(scenario, func(t *testing.T) {
			env, home := sandboxEnv(t)
			target := filepath.Join(home, "work", "cache")
			stage := filepath.Join(filepath.Dir(target), deleteStagePrefix+newID())
			mkfile(t, filepath.Join(target, "contents"), 32)
			plan := planFor(t, env, target, finding.Regenerable)
			if plan.Items[0].Blocked != "" {
				t.Fatal(plan.Items[0].Blocked)
			}
			op := Op{ID: plan.ID + "-0", PlanID: plan.ID, Path: target, Action: "delete", Time: env.Now(), Bytes: 32}
			log := executor(env).Log
			if err := log.startDeletion(op, stage, plan.Items[0]); err != nil {
				t.Fatal(err)
			}
			if scenario == "staged" {
				if err := os.Rename(target, stage); err != nil {
					t.Fatal(err)
				}
			}
			if scenario == "gone" || scenario == "receipt saved" {
				if err := os.RemoveAll(target); err != nil {
					t.Fatal(err)
				}
			}
			if scenario == "receipt saved" {
				op.Result = "done"
				if err := log.Append(op); err != nil {
					t.Fatal(err)
				}
			}
			reopened := executor(env).Log
			for range 2 {
				if err := reopened.RecordInterruptedDeletion(); err != nil {
					t.Fatal(err)
				}
			}
			ops, err := reopened.List(0)
			if err != nil || len(ops) != 1 || ops[0].Path != target || reopened.HasPendingDeletion() {
				t.Fatalf("history: %+v, %v", ops, err)
			}
			wantResult, wantPath := "failed", ""
			if scenario == "staged" {
				wantPath = stage
				if data, err := os.ReadFile(filepath.Join(stage, "contents")); err != nil || len(data) != 32 || exists(target) {
					t.Fatalf("history changed remaining contents: %v", err)
				}
			}
			if scenario == "receipt saved" {
				wantResult = "done"
			}
			if ops[0].Result != wantResult || ops[0].RetainedPath != wantPath {
				t.Fatalf("unexpected recorded outcome: %+v", ops[0])
			}
		})
	}
}

func TestLegacyDeletionReceiptsAndSeparateTrashReview(t *testing.T) {
	ctx := context.Background()
	env, home := sandboxEnv(t)
	stageName := deleteStagePrefix + newID()
	stage := filepath.Join(home, "Caches", stageName)
	target := filepath.Join(filepath.Dir(stage), "cache")
	contents := filepath.Join(stage, "contents")
	mkfile(t, contents, 32)
	log := executor(env).Log
	if err := log.Append(Op{ID: "old-0", PlanID: "old", Path: target, Action: "delete", Result: "failed", Error: "RemoveAll " + stageName + ": permission denied"}); err != nil {
		t.Fatal(err)
	}
	if err := log.Append(Op{ID: "old-1", PlanID: "old", Path: target, Action: "delete", Result: "failed", Error: "RemoveAll ./" + stageName + ": permission denied"}); err != nil {
		t.Fatal(err)
	}
	ops, err := log.List(0)
	page, pageErr := log.Page(ctx, "", 50)
	if err != nil || pageErr != nil || len(ops) != 2 || len(page.Ops) != 2 ||
		ops[0].RetainedPath != "" || page.Ops[0].RetainedPath != "" || ops[1].RetainedPath != stage || page.Ops[1].RetainedPath != stage {
		t.Fatalf("history decoded an unexpected path: %+v (%v) / %+v (%v)", ops, err, page, pageErr)
	}
	inside := planFor(t, env, contents, finding.Regenerable)
	if inside.Items[0].Blocked != stagedDeleteExplanation || inside.Bytes != 0 {
		t.Fatalf("part of the earlier remainder appeared ready for permanent deletion: %+v", inside)
	}
	whole := planFor(t, env, stage, finding.Regenerable)
	if item := whole.Items[0]; item.Action.Kind != "trash" || item.Blocked != "" || !slices.Contains(item.Warnings, remainderTrashNote) {
		t.Fatalf("the earlier remainder was not offered for the Trash: %+v", whole)
	}
	plan, err := planner(env).Plan(Request{Paths: []string{stage}, Source: "cli"})
	if err != nil || len(plan.Items) != 1 || plan.Items[0].Action.Kind != "trash" || plan.Items[0].Blocked != "" || !plan.NeedsApproval {
		t.Fatalf("explicit Trash review: %+v, %v", plan, err)
	}
}
