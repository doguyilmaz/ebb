package server

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"runtime"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestRestoreReceiptFailureReturnsMatchingCompletedResultAndTemporaryHistory(t *testing.T) {
	if os.Geteuid() == 0 || runtime.GOOS == "windows" {
		t.Skip("requires enforced owner write permissions")
	}
	c, home := cleanClient(t)
	path := filepath.Join(home, "w", "cache", "b")
	p, err := c.app.Plan(clean.Request{Paths: []string{path}, Source: "ui"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = c.app.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	result, err := c.app.Execute(context.Background(), p.ID, nil)
	if err != nil || result.Done != 1 || result.Ops[0].Action != "trash" {
		t.Fatalf("trash: %+v %v", result, err)
	}
	log := filepath.Join(sys.StateDir(c.app.Env), "oplog.jsonl")
	if err := os.Chmod(log, 0400); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.Chmod(log, 0600) })
	code, body := c.post("/api/v1/ops/"+result.Ops[0].ID+"/undo", "", true, "")
	data, _ := json.Marshal(body)
	var failure api.RestoreFailure
	if err := json.Unmarshal(data, &failure); err != nil {
		t.Fatal(err)
	}
	if code != 500 || failure.Code != "restore-incomplete" || failure.Result.ReceiptSaved || failure.Result.Operation.ID != "undo-"+result.Ops[0].ID || failure.Result.Operation.Path != path || failure.Result.Operation.Result != "done" {
		t.Fatalf("%d %+v", code, failure)
	}
	if _, err := os.Stat(path); err != nil {
		t.Fatalf("file is not back: %v", err)
	}
	var ops api.OpsResponse
	if code, _ := c.get("/api/v1/ops", &ops); code != 200 || len(ops.Ops) != 2 || ops.Ops[0].Action != "undo" || ops.Ops[0].LogError == "" {
		t.Fatalf("temporary receipt missing: %+v", ops)
	}
}
