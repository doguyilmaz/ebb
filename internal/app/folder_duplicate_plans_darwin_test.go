package app

import (
	"context"
	"crypto/sha256"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/clean"
)

func folderReviewFixture(t *testing.T, nested bool) (*App, clean.Request, []string) {
	t.Helper()
	a, _, _ := inspectionApp(t)
	root := filepath.Join(a.Env.Home(), "Documents")
	dir := root
	if nested {
		dir = filepath.Join(root, "A/Inner")
	}
	var paths []string
	for _, name := range []string{"keep.pdf", "extra-a.pdf", "extra-b.pdf"} {
		path := filepath.Join(dir, name)
		write(t, path, 2<<20)
		paths = append(paths, path)
	}
	write(t, filepath.Join(root, "unselected.txt"), 256)
	id := strings.Repeat("a", 32)
	ready := readyFolderSearch(t, a, root, id)
	req := clean.Request{FolderSearch: id, Duplicates: &clean.DuplicateSelection{ResultTime: ready.Result.Time, KeepPaths: []string{paths[0]}}, Source: "native-duplicates"}
	return a, req, paths
}

func readyFolderPlan(t *testing.T, a *App, req clean.Request) *clean.Plan {
	t.Helper()
	plan, err := a.Plan(req)
	if err != nil || len(plan.Items) != 2 || !plan.NeedsApproval {
		t.Fatalf("private duplicate review: %+v %v", plan, err)
	}
	for _, item := range plan.Items {
		if item.Blocked != "" || item.Action.Kind != "trash" || item.Path == req.Duplicates.KeepPaths[0] {
			t.Fatalf("unexpected target: %+v", item)
		}
	}
	return plan
}

func TestFolderDuplicateReviewTrashAndUndoWithoutGlobalScan(t *testing.T) {
	a, req, paths := folderReviewFixture(t, false)
	before := map[string][32]byte{}
	for _, path := range append(append([]string{}, paths...), filepath.Join(filepath.Dir(paths[0]), "unselected.txt")) {
		data, err := os.ReadFile(path)
		if err != nil {
			t.Fatal(err)
		}
		before[path] = sha256.Sum256(data)
	}
	plan := readyFolderPlan(t, a, req)
	if !a.PlanNeedsLocalOwner(plan.ID) || len(a.Pending()) != 0 {
		t.Fatal("private review entered paired pending queue")
	}
	if _, err := a.Execute(context.Background(), plan.ID, nil); !errors.Is(err, clean.ErrNeedsApproval) {
		t.Fatalf("approval bypass: %v", err)
	}
	if _, err := a.Approve(plan.ID); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(context.Background(), plan.ID, nil)
	if err != nil || result.Done != 2 || result.Refused != 0 || len(result.Ops) != 2 {
		t.Fatalf("root-child timestamps invalidated remaining extras: %+v %v", result, err)
	}
	if _, err := a.Last(); !errors.Is(err, ErrNeverScanned) {
		t.Fatalf("private execution invented scan: %v", err)
	}
	if _, err := a.Execute(context.Background(), plan.ID, nil); !errors.Is(err, ErrPlanFinished) {
		t.Fatalf("replayed review: %v", err)
	}
	if current, err := a.FolderDuplicates(context.Background(), req.FolderSearch, false); err != nil || current.State != "expired" || current.Result != nil {
		t.Fatalf("completed removal still displayed a current result: %+v %v", current, err)
	}
	for _, op := range result.Ops {
		if op.Result != "done" || op.TrashURL == "" || op.Path == paths[0] {
			t.Fatalf("invalid receipt: %+v", op)
		}
		if _, err := os.Lstat(op.Path); !os.IsNotExist(err) {
			t.Fatalf("extra not moved: %v", err)
		}
		if err := a.Undo(op.ID); err != nil {
			t.Fatal(err)
		}
	}
	for path, want := range before {
		data, err := os.ReadFile(path)
		if err != nil || sha256.Sum256(data) != want {
			t.Fatalf("keeper/unselected/restored data changed: %s %v", path, err)
		}
	}
}

func TestFolderDuplicateApprovalRejectsMissingOrReplacedRoot(t *testing.T) {
	a, req, paths := folderReviewFixture(t, false)
	plan := readyFolderPlan(t, a, req)
	root := filepath.Dir(paths[0])
	detached := root + "-detached"
	if err := os.Rename(root, detached); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(plan.ID); !errors.Is(err, ErrFolderDuplicatesChanged) {
		t.Errorf("missing root accepted approval: %v", err)
	}
	for _, path := range paths {
		write(t, path, 2<<20)
	}
	if _, err := a.Approve(plan.ID); !errors.Is(err, ErrFolderDuplicatesChanged) {
		t.Errorf("replacement root accepted approval: %v", err)
	}
	review, err := a.Review(plan.ID)
	if err != nil || review.Plan.Approved {
		t.Fatalf("invalid source changed approval state: %+v %v", review, err)
	}
}

func editFolderCopy(t *testing.T, path string) {
	t.Helper()
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	f, err := os.OpenFile(path, os.O_WRONLY, 0)
	if err != nil {
		t.Fatal(err)
	}
	_, err = f.WriteAt([]byte{42}, 120)
	closeErr := f.Close()
	if err != nil || closeErr != nil {
		t.Fatalf("fixture edit: %v %v", err, closeErr)
	}
	if err := os.Chtimes(path, info.ModTime(), info.ModTime()); err != nil {
		t.Fatal(err)
	}
}

func TestFolderDuplicateApprovalRechecksKeptAndSelectedFiles(t *testing.T) {
	for index, name := range []string{"keeper", "extra"} {
		t.Run(name, func(t *testing.T) {
			a, req, paths := folderReviewFixture(t, true)
			plan := readyFolderPlan(t, a, req)
			editFolderCopy(t, paths[index])
			if _, err := a.Approve(plan.ID); !errors.Is(err, ErrFolderDuplicatesChanged) {
				t.Fatalf("approval after editing %s: %v", name, err)
			}
			review, err := a.Review(plan.ID)
			if err != nil || review.Plan.Approved || len(a.Reviews()) != 0 {
				t.Fatalf("stale review still available: %v", err)
			}
		})
	}
}

func TestFolderDuplicateReviewRefusesChangedFilesAncestryAndProtection(t *testing.T) {
	for _, change := range []string{"keeper", "extra", "ancestry", "protection"} {
		t.Run(change, func(t *testing.T) {
			a, req, paths := folderReviewFixture(t, true)
			plan := readyFolderPlan(t, a, req)
			if _, err := a.Approve(plan.ID); err != nil {
				t.Fatal(err)
			}
			switch change {
			case "keeper":
				editFolderCopy(t, paths[0])
			case "extra":
				editFolderCopy(t, paths[1])
			case "ancestry":
				dir := filepath.Dir(paths[0])
				if err := os.Rename(dir, dir+"-retired"); err != nil {
					t.Fatal(err)
				}
				if err := os.Symlink(dir+"-retired", dir); err != nil {
					t.Fatal(err)
				}
			case "protection":
				settings := a.Settings()
				settings.Protect = append(settings.Protect, paths[1])
				if _, err := a.SaveSettings(settings); err != nil {
					t.Fatal(err)
				}
			}
			result, err := a.Execute(context.Background(), plan.ID, nil)
			if !errors.Is(err, ErrFolderDuplicatesChanged) || len(result.Ops) != 0 {
				t.Fatalf("changed selection touched data: %+v %v", result, err)
			}
			for _, path := range paths {
				if _, err := os.Stat(path); err != nil {
					t.Fatalf("lost fixture: %s %v", path, err)
				}
			}
		})
	}
}

func TestFolderDuplicateExecutionRechecksKeeperAndOwnerBetweenExtras(t *testing.T) {
	for _, change := range []string{"keeper", "cancel"} {
		t.Run(change, func(t *testing.T) {
			a, req, paths := folderReviewFixture(t, false)
			plan := readyFolderPlan(t, a, req)
			if _, err := a.Approve(plan.ID); err != nil {
				t.Fatal(err)
			}
			changed := false
			result, err := a.Execute(context.Background(), plan.ID, func(event clean.Event) {
				if event.State != "done" || changed {
					return
				}
				changed = true
				if change == "keeper" {
					editFolderCopy(t, paths[0])
				} else if _, err := a.CancelFolderDuplicates(context.Background(), req.FolderSearch); err != nil {
					t.Fatal(err)
				}
			})
			if err != nil || !changed || result.Done != 1 || result.Refused != 1 || result.Unprocessed != 0 || len(result.Ops) != 2 {
				t.Fatalf("lost partial outcome: %+v %v", result, err)
			}
			for _, op := range result.Ops {
				if op.Result == "done" {
					if err := a.Undo(op.ID); err != nil {
						t.Fatal(err)
					}
				}
			}
			for _, path := range paths {
				if _, err := os.Stat(path); err != nil {
					t.Fatal("partial operation lost keeper/retained/restored file", err)
				}
			}
		})
	}
}

func TestFolderDuplicateReviewOwnerCancellationExpiryAndDiscard(t *testing.T) {
	for _, action := range []string{"cancel", "expiry", "discard"} {
		t.Run(action, func(t *testing.T) {
			a, req, paths := folderReviewFixture(t, false)
			plan := readyFolderPlan(t, a, req)
			switch action {
			case "cancel":
				if _, err := a.CancelFolderDuplicates(context.Background(), req.FolderSearch); err != nil {
					t.Fatal(err)
				}
				if _, err := a.Approve(plan.ID); !errors.Is(err, ErrNoFolderSearch) {
					t.Fatalf("cancelled owner approved: %v", err)
				}
				if _, err := a.Review(plan.ID); !errors.Is(err, ErrNoFolderSearch) {
					t.Fatalf("cancelled owner still reviewable: %v", err)
				}
			case "expiry":
				a.mu.Lock()
				entry := a.plans[plan.ID]
				entry.privateProofExpiry.Reset(time.Millisecond)
				a.mu.Unlock()
				deadline := time.After(5 * time.Second)
				tick := time.NewTicker(time.Millisecond)
				defer tick.Stop()
				for {
					a.mu.Lock()
					retired := entry.folderDuplicates == nil && entry.folderOwner == nil && entry.privateProofExpiry == nil
					a.mu.Unlock()
					if retired {
						break
					}
					select {
					case <-tick.C:
					case <-deadline:
						t.Fatal("review proof not released")
					}
				}
				if _, err := a.Approve(plan.ID); !errors.Is(err, clean.ErrExpired) {
					t.Fatalf("expired proof approved: %v", err)
				}
				if _, err := a.Execute(context.Background(), plan.ID, nil); !errors.Is(err, clean.ErrExpired) {
					t.Fatalf("retired proof fell back to a disk scan: %v", err)
				}
			case "discard":
				if err := a.DiscardPlan(plan.ID); err != nil {
					t.Fatal(err)
				}
				if _, err := a.Execute(context.Background(), plan.ID, nil); !errors.Is(err, ErrNoPlan) {
					t.Fatalf("discarded review executed: %v", err)
				}
			}
			for _, path := range paths {
				if _, err := os.Stat(path); err != nil {
					t.Fatal("review retirement touched a file", err)
				}
			}
		})
	}
}

func TestFolderDuplicateReviewRejectsForeignTimeKeepAndMixedRequests(t *testing.T) {
	a, req, paths := folderReviewFixture(t, false)
	for _, change := range []string{"foreign-id", "old-time", "foreign-keep", "two-keeps", "generic-path", "app", "unresolved"} {
		t.Run(change, func(t *testing.T) {
			bad := req
			selection := *req.Duplicates
			bad.Duplicates = &selection
			switch change {
			case "foreign-id":
				bad.FolderSearch = strings.Repeat("f", 32)
			case "old-time":
				selection.ResultTime = selection.ResultTime.Add(-time.Second)
			case "foreign-keep":
				selection.KeepPaths = []string{filepath.Join(a.Env.Home(), "other")}
			case "two-keeps":
				selection.KeepPaths = paths[:2]
			case "generic-path":
				bad.Paths = paths[1:]
			case "app":
				bad.AppInspection = strings.Repeat("a", 32)
			case "unresolved":
				if _, err := (&clean.Planner{}).Plan(bad); err == nil {
					t.Fatal("generic planner resolved private identity")
				}
				return
			}
			if _, err := a.Plan(bad); err == nil {
				t.Fatal("invalid folder selection produced a review")
			}
		})
	}
}
