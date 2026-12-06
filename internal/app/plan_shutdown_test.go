package app

import (
	"errors"
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
)

func TestShutdownRefusesNewPlansAndApproval(t *testing.T) {
	a, _ := cleanApp(t)
	p, err := a.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "ui"})
	if err != nil {
		t.Fatal(err)
	}
	<-a.BeginShutdown()
	if _, err := a.Plan(clean.Request{FindingIDs: []string{"test.dl"}, Source: "ui"}); !errors.Is(err, ErrShuttingDown) {
		t.Errorf("closing engine created a new review: %v", err)
	}
	if _, err := a.Approve(p.ID); !errors.Is(err, ErrShuttingDown) {
		t.Errorf("closing engine accepted approval: %v", err)
	}
}
