package app

import (
	"fmt"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/clean"
)

func TestUnsavedRestoreReceiptsPreserveAppendOrderAcrossClockChanges(t *testing.T) {
	a := &App{}
	a.rememberRestore(clean.Op{ID: "undo-a", Action: "undo", Time: time.Unix(200, 0)}, "a")
	a.rememberRestore(clean.Op{ID: "undo-b", Action: "undo", Time: time.Unix(50, 0)}, "undo-a")
	saved := []clean.Op{{ID: "later", Time: time.Unix(10, 0)}, {ID: "a", Time: time.Unix(100, 0)}}
	ops := a.mergeRestoreReceipts(saved, 0)
	want := []string{"later", "undo-b", "undo-a", "a"}
	if len(ops) != len(want) {
		t.Fatalf("%+v", ops)
	}
	for i, id := range want {
		if ops[i].ID != id {
			t.Fatalf("wrong append order: %+v", ops)
		}
	}
	if got := a.mergeRestoreReceipts(saved[:1], 1); len(got) != 1 || got[0].ID != "later" {
		t.Fatalf("older receipt displaced a newer saved operation: %+v", got)
	}
}

func TestRestoreReceiptRetentionIsBoundedAndRebasesTheEvictedAnchor(t *testing.T) {
	a := &App{}
	for i := restoreReceiptLimit - 1; i >= 0; i-- {
		anchor := "saved"
		if i > 0 {
			anchor = fmt.Sprint(i - 1)
		}
		a.restoreReceipts = append(a.restoreReceipts, restoreReceipt{operation: clean.Op{ID: fmt.Sprint(i)}, beforeID: anchor})
	}
	a.rememberRestore(clean.Op{ID: "new"}, fmt.Sprint(restoreReceiptLimit-1))
	if len(a.restoreReceipts) != restoreReceiptLimit {
		t.Fatal("unbounded receipt cache")
	}
	ops := a.mergeRestoreReceipts([]clean.Op{{ID: "saved"}}, 0)
	if len(ops) != restoreReceiptLimit+1 || ops[0].ID != "new" || ops[len(ops)-1].ID != "saved" {
		t.Fatalf("eviction lost retained receipts: %d", len(ops))
	}
}

func TestSavedRestoreReceiptDoesNotAppearTwice(t *testing.T) {
	a := &App{}
	a.rememberRestore(clean.Op{ID: "undo-a"}, "a")
	got := a.mergeRestoreReceipts([]clean.Op{{ID: "undo-a"}, {ID: "a"}}, 0)
	if len(got) != 2 || got[0].ID != "undo-a" || got[1].ID != "a" {
		t.Fatalf("duplicate receipt: %+v", got)
	}
}
