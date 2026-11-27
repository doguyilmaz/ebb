package app

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestLegacyReviewRechecksSyncAtPreparationApprovalAndExecution(t *testing.T) {
	a, root := testApp(t)
	ctx := context.Background()
	path := filepath.Join(root, "docs", "legacy.bin")
	write(t, path, 2<<20)
	previous, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
	if err != nil || previous.Meta.RootIdentity != "" {
		t.Fatalf("fixture needs a legacy unbound scan: %v", err)
	}
	synced := false
	a.readReviewSyncScope = func(_ context.Context, observed string) bool {
		if observed != previous.Tree.RootPath() {
			t.Fatalf("read unexpected scope %q", observed)
		}
		return synced
	}
	request := clean.Request{Paths: []string{path}, Source: "ui"}
	approved, err := a.PlanContext(ctx, request)
	if err != nil || len(approved.Items) != 1 || approved.Items[0].Blocked != "" {
		t.Fatalf("local source should be eligible: %v", err)
	}
	if _, err := a.Approve(approved.ID); err != nil {
		t.Fatal(err)
	}
	pending, err := a.PlanContext(ctx, request)
	if err != nil {
		t.Fatal(err)
	}
	synced = true
	if p, err := a.PlanContext(ctx, request); p != nil || !errors.Is(err, ErrReviewSyncScope) {
		t.Fatalf("prepared a review from a stale snapshot: %+v %v", p, err)
	}
	if p, err := a.Approve(pending.ID); p != nil || !errors.Is(err, ErrReviewSyncScope) {
		t.Fatalf("approved a stale review: %+v %v", p, err)
	}
	if r, err := a.Execute(ctx, approved.ID, nil); r.PlanID != "" || !errors.Is(err, ErrReviewSyncScope) {
		t.Fatalf("started an approved review on the newly protected source: %+v %v", r, err)
	}
	if ops, err := a.Ops(10); err != nil || len(ops) != 0 {
		t.Fatalf("refusal changed the log: %+v %v", ops, err)
	}
	if content, err := os.ReadFile(path); err != nil || !bytes.Equal(content, make([]byte, 2<<20)) {
		t.Fatalf("review changed the fixture bytes: %v", err)
	}
	if last, err := a.Last(); err != nil || last.Meta != previous.Meta {
		t.Fatalf("the saved scan changed on refusal: %+v %v", last, err)
	}
	reads := 0
	a.readReviewSyncScope = func(context.Context, string) bool {
		reads++
		return reads == 2
	}
	if p, err := a.PlanContext(ctx, request); p != nil || !errors.Is(err, ErrReviewSyncScope) || reads != 2 {
		t.Fatalf("registered a plan after the scope changed during preparation: %+v %v", p, err)
	}
}

func TestReviewKeepsCompletedReceiptIfSyncScopeChangesBetweenItems(t *testing.T) {
	a, root := testApp(t)
	ctx := context.Background()
	first := filepath.Join(root, "docs", "first.bin")
	second := filepath.Join(root, "docs", "second.bin")
	write(t, first, 2<<20)
	write(t, second, 3<<20)
	previous, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	synced := false
	a.readReviewSyncScope = func(context.Context, string) bool { return synced }
	p, err := a.PlanContext(ctx, clean.Request{Paths: []string{first, second}, Source: "ui"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(ctx, p.ID, func(event clean.Event) {
		if event.Item == 1 && event.State == "running" {
			synced = true
		}
	})
	if !errors.Is(err, ErrReviewSyncScope) || result.Done != 1 || result.Unprocessed != 1 || len(result.Ops) != 1 ||
		result.Ops[0].Path != first || result.Ops[0].TrashURL == "" {
		t.Fatalf("partial result: %+v %v", result, err)
	}
	if content, err := os.ReadFile(second); err != nil || !bytes.Equal(content, make([]byte, 3<<20)) {
		t.Fatalf("unprocessed file bytes changed: %v", err)
	}
	if ops, err := a.Ops(10); err != nil || len(ops) != 1 || ops[0].ID != result.Ops[0].ID {
		t.Fatalf("completed receipt was lost: %+v %v", ops, err)
	}
	if last, err := a.Last(); err != nil || last.Meta != previous.Meta {
		t.Fatalf("partial result replaced the saved scan: %+v %v", last, err)
	}
	if _, err := a.Execute(ctx, p.ID, nil); !errors.Is(err, ErrPlanFinished) {
		t.Fatalf("partial review can replay: %v", err)
	}
}

func TestRecordedSyncRootAllowsExplainingKeptItemsOnly(t *testing.T) {
	snapshot := &ScanResult{Tree: tree.New(t.TempDir())}
	snapshot.Tree.Write(func(w *tree.Writer) { w.SetFlags(snapshot.Tree.Root(), tree.FlagSyncRoot) })
	a := &App{}
	source := snapshot.reviewSource()
	if err := a.verifyCleanupSource(context.Background(), source, snapshot, true); err != nil {
		t.Fatalf("cannot explain a protected review: %v", err)
	}
	if err := a.verifyCleanupSource(context.Background(), source, snapshot, false); !errors.Is(err, ErrReviewSyncScope) {
		t.Fatalf("a previously runnable review was accepted: %v", err)
	}
}
