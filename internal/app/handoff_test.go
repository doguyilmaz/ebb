package app

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/state"
)

func TestHandoffReservationBlocksWritersAndCanBeAborted(t *testing.T) {
	a, root := testApp(t)
	before, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { <-a.BeginShutdown() })
	ticket, err := a.PrepareHandoff()
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil); !errors.Is(err, ErrHandoffPreparing) {
		t.Errorf("scan admitted: %v", err)
	}
	start := a.StartScan(ScanOptions{Root: root}, nil, nil)
	_, search := a.FindDuplicates(context.Background(), root, 0, nil)
	startSearch := a.StartDuplicates(root, 0, nil, nil)
	_, execute := a.Execute(context.Background(), "unknown", nil)
	undo := a.Undo("unknown")
	_, plan := a.Plan(clean.Request{})
	_, approval := a.Approve("unknown")
	for _, err := range []error{start, search, startSearch, execute, undo, plan, approval} {
		if !errors.Is(err, ErrHandoffPreparing) {
			t.Errorf("mutation admitted while prepared: %v", err)
		}
	}
	if current, err := a.Last(); err != nil || current != before {
		t.Fatalf("reservation hid the current result: %v", err)
	}
	other, err := New(a.Env)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := other.Scan(context.Background(), ScanOptions{Root: root}, nil); !errors.Is(err, ErrWorkBusy) {
		t.Fatalf("foreign work entered reservation: %v", err)
	}
	if err := a.AbortHandoff("wrong"); !errors.Is(err, ErrHandoffTicket) {
		t.Fatalf("wrong ticket accepted: %v", err)
	}
	if _, err := a.PrepareHandoff(); !errors.Is(err, ErrHandoffPreparing) {
		t.Fatalf("wrong ticket released a reservation: %v", err)
	}
	if err := a.AbortHandoff(ticket.Ticket); err != nil {
		t.Fatal(err)
	}
	if _, err := other.Scan(context.Background(), ScanOptions{Root: root}, nil); err != nil {
		t.Fatalf("abort did not release foreign work: %v", err)
	}
	if _, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil); err != nil {
		t.Fatalf("abort did not reopen this engine: %v", err)
	}
}

func TestHandoffPreservesAllUnexecutedLiveReviews(t *testing.T) {
	for _, source := range []string{"ui", "native-apps", "mcp", "cli"} {
		for _, approved := range []bool{false, true} {
			t.Run(source+map[bool]string{false: "-unapproved", true: "-approved"}[approved], func(t *testing.T) {
				a, _ := cleanApp(t)
				p, err := a.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: source})
				if err != nil {
					t.Fatal(err)
				}
				if approved {
					if _, err := a.Approve(p.ID); err != nil {
						t.Fatal(err)
					}
				}
				if _, err := a.PrepareHandoff(); !errors.Is(err, ErrPendingReviews) {
					t.Fatalf("handoff abandoned review: %v", err)
				}
				if retained, err := a.GetPlan(p.ID); err != nil || retained.ID != p.ID || retained.Approved != approved {
					t.Fatalf("review changed: %+v %v", retained, err)
				}
			})
		}
	}
}

func TestHandoffIgnoresOnlyExpiredOrExecutedReviews(t *testing.T) {
	a, _ := cleanApp(t)
	a.plans = map[string]*planEntry{
		"expired":  {plan: &clean.Plan{Expires: a.Env.Now().Add(-time.Second)}},
		"executed": {plan: &clean.Plan{Expires: a.Env.Now().Add(time.Minute)}, ran: true},
	}
	ticket, err := a.PrepareHandoff()
	if err != nil {
		t.Fatal(err)
	}
	if err := a.AbortHandoff(ticket.Ticket); err != nil {
		t.Fatal(err)
	}
}

func TestLatePlanCannotRegisterAfterHandoffPreparation(t *testing.T) {
	a, _ := cleanApp(t)
	fresh, err := New(a.Env)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { <-fresh.BeginShutdown() })
	_, reading, release := holdReads(t)
	planned := make(chan error, 1)
	go func() {
		_, err := fresh.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "ui"})
		planned <- err
	}()
	<-reading
	ticket, err := fresh.PrepareHandoff()
	close(release)
	if err != nil {
		t.Fatal(err)
	}
	if err := <-planned; !errors.Is(err, ErrHandoffPreparing) {
		t.Fatalf("late plan escaped handoff gate: %v", err)
	}
	if err := fresh.AbortHandoff(ticket.Ticket); err != nil {
		t.Fatal(err)
	}
	if len(fresh.plans) != 0 {
		t.Fatal("a late review remained registered")
	}
}

func TestAbandonedHandoffAutomaticallyReleasesTheOSLease(t *testing.T) {
	a, _ := testApp(t)
	t.Cleanup(func() { <-a.BeginShutdown() })
	old, err := a.prepareHandoff(10 * time.Millisecond)
	if err != nil {
		t.Fatal(err)
	}
	tick := time.NewTicker(time.Millisecond)
	defer tick.Stop()
	deadline := time.NewTimer(5 * time.Second)
	defer deadline.Stop()
	for {
		lease, err := state.TryLease(a.statePath("operation.lock"))
		if err == nil {
			lease.Close()
			break
		}
		if !errors.Is(err, state.ErrLeaseBusy) {
			t.Fatal(err)
		}
		select {
		case <-tick.C:
		case <-deadline.C:
			t.Fatal("abandoned reservation retained its lease without further App requests")
		}
	}
	current, err := a.PrepareHandoff()
	if err != nil {
		t.Fatal(err)
	}
	if err := a.AbortHandoff(old.Ticket); !errors.Is(err, ErrHandoffTicket) {
		t.Fatalf("expired ticket released a new reservation: %v", err)
	}
	if err := a.CommitHandoff("wrong"); !errors.Is(err, ErrHandoffTicket) {
		t.Fatalf("wrong commit accepted: %v", err)
	}
	if err := a.AbortHandoff(current.Ticket); err != nil {
		t.Fatal(err)
	}
}

func TestHandoffWaitsForTheOwnerCompletionToReturn(t *testing.T) {
	a, root := testApp(t)
	entered, release := make(chan struct{}), make(chan struct{})
	if err := a.StartScan(ScanOptions{Root: root}, nil, func(_ *ScanResult, _ error) {
		close(entered)
		<-release
	}); err != nil {
		t.Fatal(err)
	}
	<-entered
	_, err := a.PrepareHandoff()
	close(release)
	<-a.BeginShutdown()
	if !errors.Is(err, ErrWorkBusy) {
		t.Fatalf("prepared before callback returned: %v", err)
	}
}

func TestCommittedHandoffPermanentlyClosesAdmission(t *testing.T) {
	a, root := testApp(t)
	ticket, err := a.PrepareHandoff()
	if err != nil {
		t.Fatal(err)
	}
	if err := a.CommitHandoff(ticket.Ticket); err != nil {
		t.Fatal(err)
	}
	<-a.BeginShutdown()
	if _, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil); !errors.Is(err, ErrShuttingDown) {
		t.Fatalf("committed engine accepted work: %v", err)
	}
	if err := a.AbortHandoff(ticket.Ticket); !errors.Is(err, ErrHandoffTicket) {
		t.Fatalf("committed ticket reopened the engine: %v", err)
	}
	if lease, err := state.TryLease(a.statePath("operation.lock")); err != nil {
		t.Fatalf("committed engine retained its operation lease: %v", err)
	} else {
		lease.Close()
	}
}
