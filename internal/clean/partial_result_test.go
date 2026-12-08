package clean

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestHistoryFailureRetainsTheActionThatAlreadyFinished(t *testing.T) {
	env, home := sandboxEnv(t)
	first, second := filepath.Join(home, "cache-a"), filepath.Join(home, "cache-b")
	mkfile(t, first, 4096)
	mkfile(t, second, 4096)
	p := planFor(t, env, first, finding.Regenerable)
	p.Items = append(p.Items, planFor(t, env, second, finding.Regenerable).Items...)
	if err := os.MkdirAll(filepath.Join(sys.StateDir(env), "oplog.jsonl"), 0o700); err != nil {
		t.Fatal(err)
	}
	res, err := executor(env).Execute(context.Background(), p, nil)
	if err == nil || res.Done != 1 || len(res.Ops) != 1 || res.Ops[0].Path != first || res.Ops[0].Result != "done" || res.Ops[0].LogError == "" || res.Unprocessed != 1 {
		t.Fatalf("history failure hid a completed file action: %+v, %v", res, err)
	}
	if exists(first) || !exists(second) {
		t.Fatal("cleanup must stop after the first unsaved operation")
	}
}

func TestCancelledCleanupRetainsCompletedActions(t *testing.T) {
	env, home := sandboxEnv(t)
	first, second := filepath.Join(home, "cache-a"), filepath.Join(home, "cache-b")
	mkfile(t, first, 4096)
	mkfile(t, second, 4096)
	p := planFor(t, env, first, finding.Regenerable)
	p.Items = append(p.Items, planFor(t, env, second, finding.Regenerable).Items...)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	res, err := executor(env).Execute(ctx, p, func(ev Event) {
		if ev.State == "done" {
			cancel()
		}
	})
	if !errors.Is(err, context.Canceled) || res.Done != 1 || len(res.Ops) != 1 || res.Unprocessed != 1 || exists(first) || !exists(second) {
		t.Fatalf("cancellation lost its completed action: %+v, %v", res, err)
	}
}
