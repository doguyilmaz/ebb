package app

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestUndoRefreshesTheWorkingTreeAfterReceiptAppendFailure(t *testing.T) {
	if os.Geteuid() == 0 || runtime.GOOS == "windows" {
		t.Skip("requires enforced owner write permissions")
	}
	a, home := cleanApp(t)
	path := filepath.Join(home, "w", "old.dmg")
	p, err := a.Plan(clean.Request{FindingIDs: []string{"test.dl"}})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(context.Background(), p.ID, nil)
	if err != nil || result.Done != 1 {
		t.Fatalf("trash: %+v %v", result, err)
	}
	log := filepath.Join(sys.StateDir(a.Env), "oplog.jsonl")
	if err := os.Chmod(log, 0400); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.Chmod(log, 0600) })
	if err := a.Undo(result.Ops[0].ID); err == nil {
		t.Fatal("expected unsaved receipt attention")
	}
	if _, err := os.Stat(path); err != nil {
		t.Fatalf("file was not restored: %v", err)
	}
	last, err := a.Last()
	if err != nil {
		t.Fatal(err)
	}
	if _, ok := lookupScannedFixture(t, a, last, path); !ok {
		t.Error("working tree still says the successfully restored file is missing")
	}
}

func TestRestoreScanSaveFailureKeepsItsSavedReceiptAndTruthfulOutcome(t *testing.T) {
	if os.Geteuid() == 0 || runtime.GOOS == "windows" {
		t.Skip("requires enforced owner write permissions")
	}
	a, home := cleanApp(t)
	path := filepath.Join(home, "w", "old.dmg")
	p, err := a.Plan(clean.Request{FindingIDs: []string{"test.dl"}})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(context.Background(), p.ID, nil)
	if err != nil || result.Done != 1 {
		t.Fatalf("trash: %+v %v", result, err)
	}
	state := sys.StateDir(a.Env)
	if err := os.Chmod(state, 0500); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.Chmod(state, 0700) })
	err = a.Undo(result.Ops[0].ID)
	var attention *RestoreAttentionError
	if !errors.As(err, &attention) {
		t.Fatalf("missing completed restore outcome: %v", err)
	}
	if !attention.Result.ReceiptSaved || attention.Result.ScanError == "" || attention.Result.Operation.Result != "done" {
		t.Fatalf("wrong attention: %+v", attention.Result)
	}
	if !strings.Contains(err.Error(), "restored "+path) || !strings.Contains(err.Error(), "scan again") {
		t.Fatalf("plain error loses the completed file outcome: %v", err)
	}
	if _, err := os.Stat(path); err != nil {
		t.Fatalf("file was not restored: %v", err)
	}
	ops, err := a.Ops(10)
	if err != nil || len(ops) < 2 || ops[0].Action != "undo" || ops[0].LogError != "" {
		t.Fatalf("saved restore receipt missing: %+v %v", ops, err)
	}
}

func TestConsecutiveUnsavedRestoresSkipTheAlreadyRestoredFile(t *testing.T) {
	if os.Geteuid() == 0 || runtime.GOOS == "windows" {
		t.Skip("requires enforced owner write permissions")
	}
	a, home := cleanApp(t)
	paths := []string{filepath.Join(home, "w", "old.dmg"), filepath.Join(home, "w", "second.dmg")}
	write(t, paths[1], 1<<20)
	if _, err := a.Scan(context.Background(), ScanOptions{Root: home}, nil); err != nil {
		t.Fatal(err)
	}
	p, err := a.Plan(clean.Request{Paths: paths, Source: "ui"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(context.Background(), p.ID, nil)
	if err != nil || result.Done != 2 {
		t.Fatalf("trash: %+v %v", result, err)
	}
	log := filepath.Join(sys.StateDir(a.Env), "oplog.jsonl")
	if err := os.Chmod(log, 0400); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.Chmod(log, 0600) })
	for i := 0; i < 2; i++ {
		var attention *RestoreAttentionError
		if err := a.Undo(""); !errors.As(err, &attention) || attention.Result.ReceiptSaved {
			t.Fatalf("restore %d: %v", i, err)
		}
	}
	for _, path := range paths {
		if _, err := os.Stat(path); err != nil {
			t.Fatal(err)
		}
	}
	if err := a.Undo(""); err == nil || !strings.Contains(err.Error(), "nothing to undo") {
		t.Fatalf("replayed already-restored item: %v", err)
	}
	ops, err := a.Ops(2)
	if err != nil || len(ops) != 2 || ops[0].Action != "undo" || ops[1].Action != "undo" || ops[0].ID == ops[1].ID {
		t.Fatalf("temporary receipt order/limit: %+v %v", ops, err)
	}
}
