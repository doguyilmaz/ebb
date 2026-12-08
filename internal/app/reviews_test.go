package app

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/clean"
)

func TestDiscardReviewKeepsFilesAndOtherClientRequests(t *testing.T) {
	a, root := cleanApp(t)
	p, err := a.Plan(clean.Request{Paths: []string{filepath.Join(root, "w", "old.dmg")}, Source: "ui"})
	if err != nil {
		t.Fatal(err)
	}
	external, err := a.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "mcp"})
	if err != nil {
		t.Fatal(err)
	}
	if err := a.DiscardPlan(p.ID); err != nil {
		t.Fatal(err)
	}
	if _, err := a.GetPlan(p.ID); !errors.Is(err, ErrNoPlan) {
		t.Fatal("discarded plan retained")
	}
	if _, err := os.Stat(p.Items[0].Path); err != nil {
		t.Fatal("discard changed a file", err)
	}
	if queue := a.Reviews(); len(queue) != 1 || queue[0].Plan.ID != external.ID {
		t.Fatal("discard changed another request")
	}
	if _, err := a.PrepareHandoff(); !errors.Is(err, ErrPendingReviews) {
		t.Fatal("discard bypassed another pending review")
	}
	if err := a.DiscardPlan(external.ID); err != nil {
		t.Fatal(err)
	}
	ticket, err := a.PrepareHandoff()
	if err != nil {
		t.Fatal(err)
	}
	if err := a.AbortHandoff(ticket.Ticket); err != nil {
		t.Fatal(err)
	}
}

func TestExecutingReviewCannotBeDiscardedApprovedOrExpiredOut(t *testing.T) {
	a, _ := cleanApp(t)
	p, err := a.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "ui"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	entered, release := make(chan struct{}), make(chan struct{})
	defer func() {
		select {
		case <-release:
		default:
			close(release)
		}
	}()
	done := make(chan error, 1)
	go func() {
		_, err := a.Execute(context.Background(), p.ID, func(e clean.Event) {
			if e.State == "running" {
				close(entered)
				<-release
			}
		})
		done <- err
	}()
	<-entered
	if err := a.DiscardPlan(p.ID); !errors.Is(err, ErrPlanRunning) {
		t.Fatal("discard removed an executing plan", err)
	}
	if _, err := a.Approve(p.ID); !errors.Is(err, ErrPlanRunning) {
		t.Fatal("approval changed an executing plan", err)
	}
	a.mu.Lock()
	a.plans[p.ID].plan.Expires = a.Env.Now().Add(-time.Second)
	a.mu.Unlock()
	if _, err := a.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "mcp"}); err != nil {
		t.Fatal(err)
	}
	if review, err := a.Review(p.ID); err != nil || review.State != "running" {
		t.Fatal("pruning hid an executing plan", err)
	}
	close(release)
	if err := <-done; err != nil {
		t.Fatal(err)
	}
	if err := a.DiscardPlan(p.ID); !errors.Is(err, ErrPlanFinished) {
		t.Fatal("finished execution could be discarded", err)
	}
}

func TestReviewQueueRetainsApprovalAndExpiresWithoutApproving(t *testing.T) {
	a, _ := cleanApp(t)
	p, err := a.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "mcp"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	if queue := a.Reviews(); len(queue) != 1 || queue[0].State != "approved" {
		t.Fatal("approval hid unexecuted request")
	}
	a.mu.Lock()
	a.plans[p.ID].plan.Expires = a.Env.Now()
	a.mu.Unlock()
	if _, err := a.Approve(p.ID); !errors.Is(err, clean.ErrExpired) {
		t.Fatal("expired plan approved", err)
	}
	if _, err := a.Review(p.ID); !errors.Is(err, clean.ErrExpired) {
		t.Fatal("expired plan reopened", err)
	}
	if len(a.Reviews()) != 0 {
		t.Fatal("expired review advertised as ready")
	}
}
