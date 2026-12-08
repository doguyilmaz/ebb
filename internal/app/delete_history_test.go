package app

import (
	"context"
	"os"
	"path/filepath"
	"syscall"
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/state"
)

func TestHistoryRecordsInterruptedDeletionAfterTheWorkLeaseIsReleased(t *testing.T) {
	a, root := testApp(t)
	original := filepath.Join(root, "cache")
	remaining := filepath.Join(root, ".ebb-delete-123456789abc")
	write(t, filepath.Join(remaining, "contents"), 32)
	info, err := os.Lstat(remaining)
	if err != nil {
		t.Fatal(err)
	}
	identity := info.Sys().(*syscall.Stat_t)
	lease, err := state.TryLease(a.statePath("operation.lock"))
	if err != nil {
		t.Fatal(err)
	}
	defer lease.Close()
	if err := state.SaveJSON(a.statePath("pending-deletion.json"), map[string]any{
		"operation": clean.Op{ID: "pending-0", PlanID: "pending", Path: original, Action: "delete", Time: a.Env.Now(), Bytes: 32},
		"stage":     remaining, "device": identity.Dev, "inode": identity.Ino,
	}); err != nil {
		t.Fatal(err)
	}
	log := a.OpLog()
	if err := log.Append(clean.Op{ID: "previous-0", PlanID: "previous", Path: original, Action: "delete", Time: a.Env.Now(), Result: "done"}); err != nil {
		t.Fatal(err)
	}
	uncommitted := []byte(`{"id":"pending-0","planId":"pending","result":"do`)
	receipts, err := os.OpenFile(a.statePath("oplog.jsonl"), os.O_WRONLY|os.O_APPEND, 0)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := receipts.Write(uncommitted); err != nil {
		receipts.Close()
		t.Fatal(err)
	}
	if err := receipts.Close(); err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	page, err := a.OpsPage(ctx, "", 20)
	if err != nil || len(page.Ops) != 1 || page.Ops[0].ID != "previous-0" || !log.HasPendingDeletion() {
		t.Fatalf("history reported an action that still holds the lease: %+v, %v", page, err)
	}
	lease.Close()
	reopened, err := New(a.Env)
	if err != nil {
		t.Fatal(err)
	}
	page, err = reopened.OpsPage(ctx, "", 20)
	if err != nil || len(page.Ops) != 2 || page.Ops[0].RetainedPath != remaining || page.Ops[0].Result != "failed" || page.Ops[1].ID != "previous-0" || reopened.OpLog().HasPendingDeletion() {
		t.Fatalf("reopened history omitted the remainder: %+v, %v", page, err)
	}
	rows, err := reopened.Ops(20)
	if err != nil || len(rows) != 2 || rows[0].ID != page.Ops[0].ID || rows[1].ID != "previous-0" {
		t.Fatalf("legacy history disagrees with the page: %+v, %v", rows, err)
	}
	if data, err := os.ReadFile(filepath.Join(remaining, "contents")); err != nil || len(data) != 32 {
		t.Fatalf("remaining fixture changed: %d bytes, %v", len(data), err)
	}
}
