package app

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
)

func TestSmallFileReviewCleanupAndUndoKeepTheWorkingTotalsAccurate(t *testing.T) {
	a, home := cleanApp(t)
	root := filepath.Join(home, "w")
	one, two := filepath.Join(root, "small one.txt"), filepath.Join(root, "small two.txt")
	write(t, one, 100)
	write(t, two, 150)
	if _, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil); err != nil {
		t.Fatal(err)
	}
	before, _ := a.Last()
	total := before.Tree.Node(before.Tree.Root())
	listing, err := a.Directory(context.Background(), root, "small", 10)
	if err != nil || len(listing.Items) != 2 {
		t.Fatalf("%+v %v", listing, err)
	}
	p, err := a.Plan(clean.Request{Paths: []string{one, two}})
	if err != nil || !p.NeedsApproval || p.Bytes != listing.Items[0].Bytes+listing.Items[1].Bytes || p.Bytes == 0 {
		t.Fatalf("%+v %v", p, err)
	}
	if _, err := a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(context.Background(), p.ID, nil)
	if err != nil || result.Done != 2 {
		t.Fatalf("%+v %v", result, err)
	}
	after, _ := a.Last()
	remaining := after.Tree.Node(after.Tree.Root())
	if remaining.Files != total.Files-2 || remaining.Alloc != total.Alloc-listing.Items[0].Alloc-listing.Items[1].Alloc {
		t.Fatalf("before=%+v after=%+v", total, remaining)
	}
	if before.Tree.Node(before.Tree.Root()) != total {
		t.Fatal("published pre-clean tree was mutated")
	}
	fresh, err := New(a.Env)
	if err != nil {
		t.Fatal(err)
	}
	saved, err := fresh.Last()
	if err != nil || saved.Meta.Files != uint64(remaining.Files) {
		t.Fatalf("saved totals: %+v %v", saved, err)
	}
	for _, op := range result.Ops {
		if err := a.Undo(op.ID); err != nil {
			t.Fatal(err)
		}
	}
	restored, _ := a.Last()
	back := restored.Tree.Node(restored.Tree.Root())
	if back.Alloc != total.Alloc || back.Files != total.Files {
		t.Fatalf("restored=%+v expected=%+v", back, total)
	}
	for _, path := range []string{one, two} {
		if _, err := os.Stat(path); err != nil {
			t.Fatal(err)
		}
	}
}

func TestCancelledSmallFilePlanDoesNotRegisterAReview(t *testing.T) {
	a, home := cleanApp(t)
	path := filepath.Join(home, "w", "tiny.txt")
	write(t, path, 100)
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := a.PlanContext(ctx, clean.Request{Paths: []string{path}}); !errors.Is(err, context.Canceled) {
		t.Fatal(err)
	}
	if len(a.plans) != 0 {
		t.Fatal("cancelled request registered a review")
	}
}

func TestSmallFileChangedAfterReviewIsNotRemoved(t *testing.T) {
	a, home := cleanApp(t)
	path := filepath.Join(home, "w", "tiny.txt")
	write(t, path, 100)
	p, err := a.Plan(clean.Request{Paths: []string{path}})
	if err != nil || p.Items[0].Blocked != "" {
		t.Fatalf("%+v %v", p, err)
	}
	if _, err := a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte("changed after the review"), 0600); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(context.Background(), p.ID, nil)
	if err != nil || result.Done != 0 || result.Refused != 1 || result.Failed != 0 {
		t.Fatalf("%+v %v", result, err)
	}
	contents, err := os.ReadFile(path)
	if err != nil || string(contents) != "changed after the review" {
		t.Fatalf("%q %v", contents, err)
	}
}
