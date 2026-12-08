package server

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestExecutionErrorKeepsItsCompletedResultAndUnprocessedFiles(t *testing.T) {
	c, home := cleanClient(t)
	first := filepath.Join(home, "Downloads", "one.dmg")
	second := filepath.Join(home, "Downloads", "two.dmg")
	if err := os.MkdirAll(filepath.Dir(first), 0o700); err != nil {
		t.Fatal(err)
	}
	for _, p := range []string{first, second} {
		if err := os.WriteFile(p, []byte("disposable QA installer"), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	// This test exercises receipt failure, independently of journal delivery.
	// The newly created Downloads folder must be in the fixture's baseline.
	if _, err := c.app.Scan(context.Background(), app.ScanOptions{Root: home, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	body, _ := json.Marshal(map[string]any{"paths": []string{first, second}, "source": "ui"})
	code, p := c.post("/api/v1/plans", "", true, string(body))
	if code != 200 {
		t.Fatalf("plan: %d %v", code, p)
	}
	id := p["id"].(string)
	if code, out := c.post("/api/v1/plans/"+id+"/approve", "", true, ""); code != 200 {
		t.Fatalf("approve: %d %v", code, out)
	}
	if err := os.MkdirAll(filepath.Join(sys.StateDir(c.app.Env), "oplog.jsonl"), 0o700); err != nil {
		t.Fatal(err)
	}
	code, out := c.post("/api/v1/plans/"+id+"/execute", "", true, "")
	result, ok := out["result"].(map[string]any)
	if code != 500 || out["code"] != "cleanup-incomplete" || !ok || result["planId"] != id || result["done"] != float64(1) || result["unprocessed"] != float64(1) {
		t.Fatalf("completed results disappeared behind the error: %d %v", code, out)
	}
	ops := result["ops"].([]any)
	if len(ops) != 1 {
		t.Fatal("missing completed operation")
	}
	op := ops[0].(map[string]any)
	if op["logError"] == nil || op["trashUrl"] == nil || op["trashIdentity"] == nil {
		t.Fatalf("unsaved Trash receipt lost its recovery information: %v", op)
	}
	current, err := c.app.Last()
	if err != nil {
		t.Fatal(err)
	}
	if _, exists := current.Tree.Lookup(op["path"].(string)); exists {
		t.Fatal("scan still reports the completed removal as present")
	}
	remaining := 0
	for _, path := range []string{first, second} {
		if _, err := os.Stat(path); err == nil {
			remaining++
		}
	}
	if remaining != 1 {
		t.Fatalf("expected one untouched file, got %d", remaining)
	}
	if code, out := c.post("/api/v1/plans/"+id+"/execute", "", true, ""); code != 409 || out["code"] != "plan-finished" {
		t.Fatalf("partial cleanup must never replay: %d %v", code, out)
	}
}
