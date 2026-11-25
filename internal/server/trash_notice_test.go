package server

import (
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
)

func TestPlanDoneNoticeKeepsPriorFieldsWithoutSendingTrashEntries(t *testing.T) {
	result := clean.Result{PlanID: "fixture", Done: 1, Ops: []clean.Op{{
		ID: "fixture-0", Action: "empty-trash", Result: "done",
		TrashOutcome: &clean.TrashOutcome{Removed: 1, Entries: []clean.TrashOutcomeEntry{{Name: "Draft.txt", State: "removed"}}},
	}}}
	notice := planDoneNotice(result)
	if notice.PlanID != result.PlanID || notice.Done != result.Done ||
		notice.Ops[0].ID != result.Ops[0].ID || notice.Ops[0].TrashOutcome != nil ||
		result.Ops[0].TrashOutcome == nil {
		t.Fatal("notification must omit the new detail without changing the execution response")
	}
}
