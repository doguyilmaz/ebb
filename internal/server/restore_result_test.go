package server

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestRestoreDistinguishesBusyEngineFromItemRefusal(t *testing.T) {
	s := &Server{}
	for _, tc := range []struct {
		err    error
		status int
		code   string
	}{
		{app.ErrScanRunning, 409, "scan-running"},
		{app.ErrSearching, 409, "searching"},
		{app.ErrCleaning, 409, "cleaning"},
		{app.ErrWorkBusy, 409, "operation-busy"},
		{clean.ErrReceiptChanged, 409, "history-changed"},
		{errors.New("destination occupied"), 400, ""},
	} {
		status, body := failureResponse(s.restoreResult(tc.err))
		payload, ok := body.(map[string]string)
		if !ok || status != tc.status || payload["code"] != tc.code || payload["error"] != tc.err.Error() {
			t.Errorf("restore %v: got %d %v", tc.err, status, body)
		}
	}
}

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

func TestReviewedRestoreMustMatchTheActualReceipt(t *testing.T) {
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
	if err != nil || result.Done != 1 {
		t.Fatalf("trash: %v", err)
	}
	op := result.Ops[0]
	request := func(expected clean.Op) int {
		data, err := json.Marshal(expected)
		if err != nil {
			t.Fatal(err)
		}
		code, _ := c.post("/api/v1/ops/"+op.ID+"/restore-reviewed", "", true, string(data))
		return code
	}
	for _, change := range []func(*clean.Op){
		func(o *clean.Op) { o.PlanID = "other" },
		func(o *clean.Op) { o.TrashIdentity = "changed" },
		func(o *clean.Op) { o.TrashURL += ".old" },
		func(o *clean.Op) { o.Path += ".old" },
		func(o *clean.Op) { o.Bytes++ },
	} {
		expected := op
		change(&expected)
		if code := request(expected); code != 409 {
			t.Fatalf("changed record returned %d", code)
		}
		if _, err := os.Lstat(path); !os.IsNotExist(err) {
			t.Fatalf("unexpected destination: %v", err)
		}
	}
	if code := request(op); code != 204 {
		t.Fatalf("restore: %d", code)
	}
	if _, err := os.Lstat(path); err != nil {
		t.Fatal(err)
	}
}
