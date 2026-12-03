package app

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestReviewChecksForNewlySyncedDescendantsOfASelectedFolder(t *testing.T) {
	a, root := testApp(t)
	ctx := context.Background()
	folder := filepath.Join(root, "Projects")
	file := filepath.Join(folder, "Studio Archive", "current.bin")
	write(t, file, 2<<20)
	if _, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	newlySynced := false
	a.readReviewDirectory = func(_ context.Context, path string, device, inode uint64) error {
		if path != a.Links.Real(folder) || device == 0 || inode == 0 {
			t.Fatalf("unexpected directory check %q", path)
		}
		if newlySynced {
			return &os.PathError{Op: "check folder", Path: filepath.Dir(file), Err: walk.ErrCleanupDirectorySynced}
		}
		return nil
	}
	request := clean.Request{Paths: []string{folder}, Source: "ui"}
	pending, err := a.PlanContext(ctx, request)
	if err != nil || len(pending.Items) != 1 || pending.Items[0].Blocked != "" {
		t.Fatalf("initial review did not select the local folder: %v", err)
	}
	newlySynced = true
	if plan, err := a.PlanContext(ctx, request); plan != nil || !errors.Is(err, ErrReviewSyncScope) || !strings.Contains(err.Error(), filepath.Dir(file)) {
		t.Errorf("a new review accepted the enclosing folder: %v", err)
	}
	if plan, err := a.Approve(pending.ID); plan != nil || !errors.Is(err, ErrReviewSyncScope) {
		t.Errorf("approved the enclosing folder after a descendant changed: %v", err)
	}
	if ops, err := a.Ops(10); err != nil || len(ops) != 0 {
		t.Fatalf("read-only review changed the log: %+v %v", ops, err)
	}
}

func TestReviewKeepsCompletedReceiptWhenASelectedFolderCannotBeRechecked(t *testing.T) {
	a, root := testApp(t)
	ctx := context.Background()
	first := filepath.Join(root, "A Local", "first.bin")
	folder := filepath.Join(root, "Projects")
	file := filepath.Join(folder, "Studio Archive", "current.bin")
	write(t, first, 2<<20)
	write(t, file, 3<<20)
	previous, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	available := true
	a.readReviewDirectory = func(_ context.Context, path string, _, _ uint64) error {
		if path != a.Links.Real(folder) {
			t.Fatalf("checked an unexpected folder: %q", path)
		}
		if !available {
			return os.ErrPermission
		}
		return nil
	}
	p, err := a.PlanContext(ctx, clean.Request{Paths: []string{first, folder}, Source: "ui"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(ctx, p.ID, func(event clean.Event) {
		if event.Item == 1 && event.State == "running" {
			available = false
		}
	})
	if !errors.Is(err, ErrReviewDirectoryChanged) || result.Done != 1 || result.Unprocessed != 1 || len(result.Ops) != 1 || result.Ops[0].Path != first {
		t.Fatalf("incorrect partial result: %+v, %v", result, err)
	}
	if last, err := a.Last(); err != nil || last.Meta != previous.Meta {
		t.Fatalf("an unverified result changed the saved scan: %v", err)
	}
	if content, err := os.ReadFile(file); err != nil || !bytes.Equal(content, make([]byte, 3<<20)) {
		t.Fatalf("the unverified folder changed: %v", err)
	}
	if _, err := a.Execute(ctx, p.ID, nil); !errors.Is(err, ErrPlanFinished) {
		t.Fatalf("the result can replay: %v", err)
	}
	if err := a.Undo(result.Ops[0].ID); err != nil {
		t.Fatalf("the completed receipt could not restore the local file: %v", err)
	}
	if content, err := os.ReadFile(first); err != nil || !bytes.Equal(content, make([]byte, 2<<20)) {
		t.Fatalf("the restored file differs: %v", err)
	}
}

func TestReviewRechecksANewSyncBoundaryBelowTheSavedRoot(t *testing.T) {
	a, root := testApp(t)
	ctx := context.Background()
	folder := filepath.Join(root, "Projects", "Studio Archive")
	file := filepath.Join(folder, "current.bin")
	write(t, file, 2<<20)
	if _, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	synced := false
	a.readReviewSyncScope = func(_ context.Context, observed string) bool {
		return synced && filepath.Base(observed) == filepath.Base(folder)
	}
	request := clean.Request{Paths: []string{file}, Source: "ui"}
	pending, err := a.PlanContext(ctx, request)
	if err != nil || len(pending.Items) != 1 || pending.Items[0].Blocked != "" {
		t.Fatalf("initial review did not select the local fixture: %v", err)
	}
	synced = true
	if plan, err := a.PlanContext(ctx, request); plan != nil || !errors.Is(err, ErrReviewSyncScope) {
		t.Errorf("a new review accepted a newly synced target: %v", err)
	}
	if plan, err := a.Approve(pending.ID); plan != nil || !errors.Is(err, ErrReviewSyncScope) {
		t.Errorf("approved a target after it became synced: %v", err)
	}
	if ops, err := a.Ops(10); err != nil || len(ops) != 0 {
		t.Fatalf("review changed the log: %+v %v", ops, err)
	}
	if content, err := os.ReadFile(file); err != nil || !bytes.Equal(content, make([]byte, 2<<20)) {
		t.Fatalf("review changed the fixture bytes: %v", err)
	}
}

func TestReviewKeepsEarlierReceiptWhenANestedTargetStartsSyncing(t *testing.T) {
	a, root := testApp(t)
	ctx := context.Background()
	local := filepath.Join(root, "A Local", "first.bin")
	folder := filepath.Join(root, "Projects", "Studio Archive")
	target := filepath.Join(folder, "current.bin")
	write(t, local, 2<<20)
	write(t, target, 3<<20)
	previous, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	synced := false
	a.readReviewSyncScope = func(_ context.Context, observed string) bool {
		return synced && filepath.Base(observed) == filepath.Base(folder)
	}
	// Review the directory itself along with the separate local file.
	plan, err := a.PlanContext(ctx, clean.Request{Paths: []string{local, folder}, Source: "ui"})
	if err != nil || len(plan.Items) != 2 {
		t.Fatalf("initial local review: %v", err)
	}
	if _, err := a.Approve(plan.ID); err != nil {
		t.Fatal(err)
	}
	receipt, err := a.Execute(ctx, plan.ID, func(event clean.Event) {
		if event.Item == 1 && event.State == "running" {
			synced = true
		}
	})
	if !errors.Is(err, ErrReviewSyncScope) || receipt.Done != 1 || receipt.Unprocessed != 1 || len(receipt.Ops) != 1 ||
		receipt.Ops[0].Path != local || receipt.Ops[0].TrashURL == "" {
		t.Fatalf("incorrect partial result: %+v, %v", receipt, err)
	}
	if content, err := os.ReadFile(target); err != nil || !bytes.Equal(content, make([]byte, 3<<20)) {
		t.Fatalf("newly protected folder changed: %v", err)
	}
	if last, err := a.Last(); err != nil || last.Meta != previous.Meta {
		t.Fatalf("partial result replaced the saved scan: %v", err)
	}
	if saved, err := a.Ops(10); err != nil || len(saved) != 1 || saved[0].ID != receipt.Ops[0].ID {
		t.Fatalf("completed receipt was lost: %+v, %v", saved, err)
	}
	if _, err := a.Execute(ctx, plan.ID, nil); !errors.Is(err, ErrPlanFinished) {
		t.Fatalf("partial review can replay: %v", err)
	}
	if err := a.Undo(receipt.Ops[0].ID); err != nil {
		t.Fatalf("the completed receipt could not restore the local file: %v", err)
	}
	if content, err := os.ReadFile(local); err != nil || !bytes.Equal(content, make([]byte, 2<<20)) {
		t.Fatalf("local file did not return intact: %v", err)
	}
}

func TestReviewSyncScopeChecksTheDirectoryContainingALeafLink(t *testing.T) {
	a, root := testApp(t)
	ctx := context.Background()
	synced := filepath.Join(root, "Projects", "Studio Archive")
	file := filepath.Join(synced, "current.bin")
	write(t, file, 2<<20)
	local := filepath.Join(root, "Local", "Archive shortcut")
	if err := os.MkdirAll(filepath.Dir(local), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(synced, local); err != nil {
		t.Fatal(err)
	}
	saved, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	checkedLocal := false
	a.readReviewSyncScope = func(_ context.Context, observed string) bool {
		if filepath.Base(observed) == filepath.Base(local) {
			t.Fatalf("scope check followed the leaf link %q", observed)
		}
		checkedLocal = checkedLocal || filepath.Base(observed) == filepath.Base(filepath.Dir(local))
		return filepath.Base(observed) == filepath.Base(synced)
	}
	if err := a.verifyCleanupTarget(ctx, saved.reviewSource(), clean.Item{Path: local}, nil); err != nil || !checkedLocal {
		t.Fatalf("the scope check did not use the shortcut's containing directory: %v", err)
	}
	if plan, err := a.PlanContext(ctx, clean.Request{Paths: []string{file}, Source: "ui"}); plan != nil || !errors.Is(err, ErrReviewSyncScope) {
		t.Fatalf("the file under the synced folder was reviewable: %+v, %v", plan, err)
	}
}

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
			return false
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
	a.readReviewSyncScope = func(_ context.Context, observed string) bool {
		if observed != previous.Tree.RootPath() {
			return false
		}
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

func TestReviewCannotApproveOrRunAfterLosingAccessToAnItem(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("requires unprivileged directory access")
	}
	a, root := testApp(t)
	ctx := context.Background()
	first := filepath.Join(root, "A", "earlier.bin")
	parent := filepath.Join(root, "Z", "session")
	second := filepath.Join(parent, "recording.wav")
	write(t, first, 2<<20)
	write(t, second, 2<<20)
	if _, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	review, err := a.PlanContext(ctx, clean.Request{Paths: []string{first, second}, Source: "ui"})
	if err != nil {
		t.Fatal(err)
	}
	if err := os.Chmod(parent, 0); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { os.Chmod(parent, 0700) })
	if approved, err := a.Approve(review.ID); approved != nil || !errors.Is(err, ErrReviewItemUnavailable) || !strings.Contains(err.Error(), "access denied") || !strings.Contains(err.Error(), second) {
		t.Errorf("approval while the location was inaccessible: %+v, %v", approved, err)
	}
	if err := os.Chmod(parent, 0700); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(review.ID); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(ctx, review.ID, func(event clean.Event) {
		if event.State == "running" && event.Path == second {
			if err := os.Chmod(parent, 0); err != nil {
				t.Fatal(err)
			}
		}
	})
	if !errors.Is(err, ErrReviewItemUnavailable) || !strings.Contains(err.Error(), "access denied") || result.Done != 1 || result.Unprocessed != 1 ||
		len(result.Ops) != 1 || result.Ops[0].Path != first || result.Ops[0].TrashURL == "" {
		t.Fatalf("partial cleanup: %+v, %v", result, err)
	}
	if err := os.Chmod(parent, 0700); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Execute(ctx, review.ID, nil); !errors.Is(err, ErrPlanFinished) {
		t.Fatalf("replay: %v", err)
	}
	if err := a.Undo(result.Ops[0].ID); err != nil {
		t.Fatal(err)
	}
	for _, path := range []string{first, second} {
		if data, err := os.ReadFile(path); err != nil || !bytes.Equal(data, make([]byte, 2<<20)) {
			t.Fatalf("file not preserved: %s, %v", path, err)
		}
	}
}
