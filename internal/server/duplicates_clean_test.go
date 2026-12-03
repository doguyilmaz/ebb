package server

import (
	"bytes"
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/clean"
)

func TestDuplicatePlanAPIRefusesAChangedKeptCopyAndPreservesApprovalAndUndo(t *testing.T) {
	c, home := cleanClient(t)
	kept, extra := filepath.Join(home, "w", "keep.bin"), filepath.Join(home, "w", "extra.bin")
	content := bytes.Repeat([]byte{7}, 1<<20)
	for _, path := range []string{kept, extra} {
		if err := os.WriteFile(path, content, 0o600); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := c.app.Scan(context.Background(), app.ScanOptions{Root: home, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	search, err := c.app.FindDuplicates(context.Background(), "", 1<<20, nil)
	if err != nil || len(search.Groups) != 1 {
		t.Fatalf("search: %+v %v", search, err)
	}
	request := api.PlanRequest{Source: "mcp", Duplicates: &clean.DuplicateSelection{ResultTime: search.Time, KeepPaths: []string{kept}}}
	body, err := json.Marshal(request)
	if err != nil {
		t.Fatal(err)
	}
	code, plan := c.post("/api/v1/plans", "", true, string(body))
	if code != 200 || plan["needsApproval"] != true {
		t.Fatalf("plan: %d %v", code, plan)
	}
	id := plan["id"].(string)
	var recorded clean.Plan
	if code, _ := c.get("/api/v1/plans/"+id, &recorded); code != 200 ||
		recorded.DuplicateResultTime == nil || !recorded.DuplicateResultTime.Equal(search.Time) ||
		len(recorded.DuplicateKeepPaths) != 1 || recorded.DuplicateKeepPaths[0] != kept ||
		len(recorded.Items) != 1 || recorded.Items[0].Path != extra || recorded.Items[0].DuplicateKeeperPath != kept {
		t.Fatalf("reopened duplicate review: %d %+v", code, recorded)
	}
	if code, _ := c.post("/api/v1/plans/"+id+"/execute", "", true, ""); code != 409 {
		t.Fatal("duplicate approval boundary was bypassed")
	}
	if code, out := c.post("/api/v1/plans/"+id+"/approve", "", true, ""); code != 200 || out["approved"] != true {
		t.Fatalf("unchanged copies: %d %v", code, out)
	}
	if err := os.WriteFile(kept, bytes.Repeat([]byte{9}, len(content)), 0o600); err != nil {
		t.Fatal(err)
	}
	if code, out := c.post("/api/v1/plans/"+id+"/approve", "", true, ""); code != 409 || out["code"] != "duplicates-changed" {
		t.Fatalf("approval after keeper edit: %d %v", code, out)
	}
	if len(c.app.Pending()) != 0 || len(c.app.Reviews()) != 0 {
		t.Fatal("stale review returned to the queue")
	}
	if code, out := c.post("/api/v1/plans/"+id+"/execute", "", true, ""); code != 409 || out["code"] != "needs-approval" {
		t.Fatalf("failed approval still allowed execution: %d %v", code, out)
	}
	if data, err := os.ReadFile(extra); err != nil || !bytes.Equal(data, content) {
		t.Fatal("extra copy changed after its kept copy was edited")
	}
	if code, out := c.post("/api/v1/plans", "", true, string(body)); code != 409 || out["code"] != "duplicates-changed" {
		t.Fatalf("stale search: %d %v", code, out)
	}
	if err := os.WriteFile(kept, content, 0o600); err != nil {
		t.Fatal(err)
	}
	search, err = c.app.FindDuplicates(context.Background(), "", 1<<20, nil)
	if err != nil {
		t.Fatal(err)
	}
	request.Duplicates.ResultTime = search.Time
	body, err = json.Marshal(request)
	if err != nil {
		t.Fatal(err)
	}
	code, plan = c.post("/api/v1/plans", "", true, string(body))
	if code != 200 {
		t.Fatalf("fresh plan: %d %v", code, plan)
	}
	id = plan["id"].(string)
	c.post("/api/v1/plans/"+id+"/approve", "", true, "")
	code, result := c.post("/api/v1/plans/"+id+"/execute", "", true, "")
	if code != 200 || result["done"] != float64(1) {
		t.Fatalf("verified cleanup: %d %v", code, result)
	}
	data, _ := json.Marshal(result)
	var typed api.PlanResult
	if err := json.Unmarshal(data, &typed); err != nil || len(typed.Ops) != 1 {
		t.Fatalf("operation result: %v", err)
	}
	if code, out := c.post("/api/v1/ops/"+typed.Ops[0].ID+"/undo", "", true, ""); code != 204 {
		t.Fatalf("undo: %d %v", code, out)
	}
	for _, path := range []string{kept, extra} {
		if data, err := os.ReadFile(path); err != nil || !bytes.Equal(data, content) {
			t.Fatalf("not restored: %s %v", path, err)
		}
	}
}

func TestUnavailableExtraCopyRetiresTheSavedDuplicateReview(t *testing.T) {
	c, home := cleanClient(t)
	kept, extra := filepath.Join(home, "w", "keep.bin"), filepath.Join(home, "w", "extra.bin")
	for _, path := range []string{kept, extra} {
		if err := os.WriteFile(path, make([]byte, 1<<20), 0600); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := c.app.Scan(t.Context(), app.ScanOptions{Root: home, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	search, err := c.app.FindDuplicates(t.Context(), "", 1<<20, nil)
	if err != nil {
		t.Fatal(err)
	}
	p, err := c.app.Plan(clean.Request{Source: "ui", Duplicates: &clean.DuplicateSelection{ResultTime: search.Time, KeepPaths: []string{kept}}})
	if err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(extra, extra+".away"); err != nil {
		t.Fatal(err)
	}
	approve := "/api/v1/plans/" + p.ID + "/approve"
	if status, response := c.post(approve, "", true, ""); status != 409 || response["code"] != "duplicates-changed" {
		t.Fatalf("missing extra: %d %v", status, response)
	}
	if err := os.Rename(extra+".away", extra); err != nil {
		t.Fatal(err)
	}
	if status, response := c.post(approve, "", true, ""); status != 409 || response["code"] != "duplicates-changed" || len(c.app.Reviews()) != 0 {
		t.Fatalf("retired review: %d %v", status, response)
	}
}
