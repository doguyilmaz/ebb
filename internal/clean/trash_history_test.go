package clean

import (
	"context"
	"fmt"
	"strings"
	"testing"
)

func TestLargeTrashReceiptRetainsCountsAndDoesNotBlockHistory(t *testing.T) {
	log := OpenOpLog(t.TempDir())
	if err := log.Append(Op{ID: "older", Result: "done"}); err != nil {
		t.Fatal(err)
	}
	entries := make([]TrashOutcomeEntry, 10_000)
	for i := range entries {
		entries[i] = TrashOutcomeEntry{Name: fmt.Sprintf("%05d-%s", i, strings.Repeat("a", 220)), State: trashRemoved}
	}
	first := entries[0]
	last := TrashOutcomeEntry{Name: "Protected at end", State: trashKept, Reason: "Protected folder"}
	entries[len(entries)-1] = last
	outcome := &TrashOutcome{Removed: len(entries) - 1, Kept: 1, Entries: entries}
	if err := log.Append(Op{ID: "trash", Action: "empty-trash", Result: "done", TrashOutcome: outcome}); err != nil {
		t.Fatal(err)
	}
	page, err := log.Page(context.Background(), "", 10)
	if err != nil || len(page.Ops) != 2 || page.Ops[1].ID != "older" {
		t.Fatalf("cannot page across large Trash receipt: %v", err)
	}
	got := page.Ops[0].TrashOutcome
	if got == nil || got.Removed != len(entries)-1 || got.Kept != 1 || len(got.Entries) == 0 || len(got.Entries) >= len(entries) ||
		got.Entries[0] != last || len(outcome.Entries) != len(entries) || outcome.Entries[0] != first {
		t.Fatal("history should trim only its copy of named rows and keep exact totals")
	}
	if listed, err := log.List(2); err != nil || len(listed) != 2 || listed[0].TrashOutcome.Removed != len(entries)-1 {
		t.Fatalf("cannot read legacy list across large Trash receipt: %v", err)
	}
}
