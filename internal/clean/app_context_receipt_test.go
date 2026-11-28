package clean

import (
	"bytes"
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
)

func TestAppContextSurvivesExecutionHistoryAndExactRestore(t *testing.T) {
	for _, relation := range []string{"container-metadata", "native-host", "recent-documents", "launch-agent-reference"} {
		t.Run(relation, func(t *testing.T) {
			env, home := sandboxEnv(t)
			path := filepath.Join(home, "w", "owned-data")
			mkfile(t, path, 128)
			want, err := os.ReadFile(path)
			if err != nil {
				t.Fatal(err)
			}
			p, err := planner(env, findingFor(path, finding.Caution, finding.Action{Kind: "trash"})).Plan(Request{Paths: []string{path}})
			if err != nil {
				t.Fatal(err)
			}
			context := AppReviewContext{Name: "Harbor", Role: "data", Relation: relation}
			if relation == "container-metadata" {
				context.Identifier = "org.fixture.Harbor"
			} else if relation == "native-host" {
				context.Browser = "Google Chrome"
				context.Program = "/Applications/Harbor.app/Contents/MacOS/Host"
			} else if relation == "launch-agent-reference" {
				context.ServiceLabel = "org.fixture.Harbor.helper"
				context.Program = "/Applications/Harbor.app/Contents/MacOS/Worker"
			}
			wantContext := context
			p.Items[0].AppContext = &context
			p.Approved = true
			ex := executor(env)
			result, err := ex.Execute(t.Context(), p, nil)
			if err != nil || result.Done != 1 {
				t.Fatalf("execute: %+v %v", result, err)
			}
			op := result.Ops[0]
			if op.AppContext == nil || *op.AppContext != wantContext {
				t.Fatalf("lost execution context: %+v", op)
			}
			// Returned receipts are snapshots, not pointers into a mutable review.
			p.Items[0].AppContext.Name = "Changed review"
			if *op.AppContext != wantContext {
				t.Fatal("receipt changed with review")
			}
			log := OpenOpLog(filepath.Dir(ex.Log.path))
			page, err := log.Page(t.Context(), "", 10)
			if err != nil || len(page.Ops) != 1 || page.Ops[0].AppContext == nil || *page.Ops[0].AppContext != wantContext {
				t.Fatalf("reopened history: %+v %v", page, err)
			}
			// Context cannot authorize overwriting a newer file at the old path.
			if err := os.WriteFile(path, []byte("newer file"), 0600); err != nil {
				t.Fatal(err)
			}
			if _, err := Restore(env, log, op.ID); err == nil {
				t.Fatal("restore replaced a newer file")
			}
			got, err := os.ReadFile(path)
			if err != nil || string(got) != "newer file" {
				t.Fatal("collision changed the newer file")
			}
			if err := os.Remove(path); err != nil {
				t.Fatal(err)
			}
			restored, err := Restore(env, log, op.ID)
			if err != nil || restored.AppContext == nil || *restored.AppContext != wantContext {
				t.Fatalf("restore: %+v %v", restored, err)
			}
			got, err = os.ReadFile(path)
			if err != nil || !bytes.Equal(got, want) {
				t.Fatal("restore changed original bytes")
			}
			history, err := log.List(0)
			if err != nil || len(history) != 2 || history[0].AppContext == nil || *history[0].AppContext != wantContext {
				t.Fatalf("restored history: %+v %v", history, err)
			}
		})
	}
}

func TestAppContextCannotBypassExecutionRefusal(t *testing.T) {
	env, home := sandboxEnv(t)
	path := filepath.Join(home, "w", "owned")
	mkfile(t, path, 128)
	p, err := planner(env, findingFor(path, finding.Caution, finding.Action{Kind: "trash"})).Plan(Request{Paths: []string{path}})
	if err != nil {
		t.Fatal(err)
	}
	p.Approved = true
	p.Items[0].Blocked = "fixture refusal"
	p.Items[0].AppContext = &AppReviewContext{Name: "Harbor", Role: "data", Relation: "container-metadata"}
	result, err := executor(env).Execute(context.Background(), p, nil)
	if err != nil || result.Refused != 1 || !exists(path) || result.Ops[0].AppContext == nil {
		t.Fatalf("context changed refusal: %+v %v", result, err)
	}
}

func TestLegacyOperationDecodesWithoutInventedAppContext(t *testing.T) {
	var op Op
	if err := json.Unmarshal([]byte(`{"id":"old","path":"/Library/Containers/uuid","action":"trash","result":"done"}`), &op); err != nil {
		t.Fatal(err)
	}
	if op.AppContext != nil {
		t.Fatal("legacy receipt inferred an app")
	}
}
