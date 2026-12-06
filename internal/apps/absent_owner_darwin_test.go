//go:build darwin && cgo

package apps

import (
	"context"
	"errors"
	"testing"
	"time"
)

func TestAbsentApplicationOwnerOnlyNarrowsPrivateProof(t *testing.T) {
	env, observation, _, _ := absentFixture(t)
	env.Time = time.Now()
	ctx := context.Background()
	absent, _, err := observation.VerifyAbsent(ctx, env)
	if err != nil {
		t.Fatal(err)
	}
	refusal := errors.New("retired private owner")
	valid := true
	deadline := env.Now().Add(time.Minute)
	bound, err := absent.BindOwner(deadline, func() error {
		if !valid {
			return refusal
		}
		return nil
	})
	if err != nil {
		t.Fatal(err)
	}
	if err := bound.CheckLocation(ctx); err != nil {
		t.Fatal(err)
	}
	if _, err := bound.BindOwner(deadline.Add(time.Hour), func() error { return nil }); err == nil {
		t.Fatal("owner/deadline could be weakened by rebinding")
	}
	valid = false
	if err := bound.CheckLocation(ctx); !errors.Is(err, refusal) {
		t.Fatalf("retired owner accepted: %v", err)
	}
	valid = true
	env.Time = deadline
	if err := bound.CheckLocation(ctx); !errors.Is(err, ErrAppAbsenceUnknown) {
		t.Fatalf("expired owner accepted: %v", err)
	}
	if _, err := (AbsentApplication{}).BindOwner(deadline.Add(time.Hour), func() error { return nil }); err == nil {
		t.Fatal("empty owner minted private proof")
	}
	if _, err := absent.BindOwner(deadline.Add(time.Hour), nil); err == nil {
		t.Fatal("nil owner accepted")
	}
}
