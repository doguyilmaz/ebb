package clean

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
)

func TestUndoReportsTheActualRestoreWhenReceiptAppendFails(t *testing.T) {
	if os.Geteuid() == 0 || runtime.GOOS == "windows" {
		t.Skip("requires enforced owner write permissions")
	}
	env, home := sandboxEnv(t)
	path := filepath.Join(home, "w", "app-data.bin")
	want := []byte("fixture bytes must survive a failed restore receipt")
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, want, 0600); err != nil {
		t.Fatal(err)
	}
	p, err := planner(env, findingFor(path, finding.Caution, finding.Action{Kind: "trash"})).Plan(Request{Paths: []string{path}})
	if err != nil {
		t.Fatal(err)
	}
	p.Approved = true
	ex := executor(env)
	result, err := ex.Execute(context.Background(), p, nil)
	if err != nil || result.Done != 1 {
		t.Fatalf("trash: %+v %v", result, err)
	}
	op := result.Ops[0]
	if err := ex.Log.Append(Op{ID: "later-refusal", Action: "trash", Result: "refused"}); err != nil {
		t.Fatal(err)
	}
	if err := os.Chmod(ex.Log.path, 0400); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.Chmod(ex.Log.path, 0600) })
	err = Undo(env, ex.Log, op.ID)
	if err == nil {
		t.Fatal("expected the receipt append to fail")
	}
	got, readErr := os.ReadFile(path)
	if readErr != nil || !bytes.Equal(got, want) || exists(op.TrashURL) {
		t.Fatalf("restore did not preserve exact bytes: %v", readErr)
	}
	var receiptErr *RestoreReceiptError
	if !errors.As(err, &receiptErr) || receiptErr.PreviousID != "later-refusal" {
		t.Fatalf("unsaved restore lost its position in history: %v", err)
	}
	var restored interface{ RestoredOperation() Op }
	if !errors.As(err, &restored) {
		t.Error("successful file restore lost its structured outcome on receipt failure")
	}
	if !strings.Contains(err.Error(), "restored") {
		t.Errorf("caller cannot tell the file is already back: %v", err)
	}
}
