package svc

import (
	"context"
	"errors"
	"os"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

type reviewOnlyControl struct {
	*fixtureControl
	target *serviceTarget
}

func (c reviewOnlyControl) candidate(context.Context) (serviceCandidate, error) { return c.value, nil }
func (c reviewOnlyControl) inspect(ctx context.Context) (serviceTarget, error) {
	if c.target != nil {
		return *c.target, nil
	}
	return c.fixtureControl.inspect(ctx)
}

func reviewFixture(t *testing.T, f *transitionFixture, action string, targets ...serviceTarget) api.ServiceReview {
	t.Helper()
	previous := f.env.RunFn
	f.env.RunFn = func(_ string, name string, args ...string) ([]byte, error) {
		if name != "launchctl" || len(args) == 0 || args[0] != "print-disabled" {
			t.Fatalf("review attempted %s %v", name, args)
		}
		if f.disabled {
			return []byte(`"com.doguyilmaz.ebb" => disabled`), nil
		}
		return nil, nil
	}
	defer func() { f.env.RunFn = previous }()
	control := reviewOnlyControl{fixtureControl: f.control}
	if len(targets) > 0 {
		control.target = &targets[0]
	}
	review, err := f.s.review(context.Background(), action, control)
	if err != nil {
		t.Fatal(err)
	}
	return review
}

func TestServiceReviewChecksWithoutQueuingStoppingOrChangingDefinition(t *testing.T) {
	f := transitionSetup(t, true)
	if err := WriteStatus(f.s.StateDir, api.Daemon{Version: "0.8.7"}); err != nil {
		t.Fatal(err)
	}
	review := reviewFixture(t, f, "restart")
	if !review.Available || len(review.Token) != 64 || review.CurrentVersion != "0.8.7" || review.CandidateVersion != "0.8.7" {
		t.Fatalf("%+v", review)
	}
	path, _ := f.s.Definition()
	data, _ := os.ReadFile(path)
	if string(data) != f.previous || f.bootouts != 0 || f.control.commits != 0 {
		t.Fatal("review changed the service")
	}
	for _, path := range []string{f.s.changePath(), f.s.backupPath()} {
		if _, err := os.Stat(path); !os.IsNotExist(err) {
			t.Fatal("review wrote a change or backup")
		}
	}
	f.s.ReviewToken = review.Token
	if _, err := f.s.transition(context.Background(), "restart", f.control); err != nil {
		t.Fatalf("unchanged reviewed transition: %v", err)
	}
}

func TestServiceConfirmationRefusesChangedReviewedSetupBeforePreparation(t *testing.T) {
	for _, mutation := range []string{"candidate", "version", "definition", "mode", "loaded-process", "wanted", "login-preference", "action"} {
		t.Run(mutation, func(t *testing.T) {
			f := transitionSetup(t, true)
			review := reviewFixture(t, f, "install")
			if !review.Available {
				t.Fatal(review)
			}
			f.s.ReviewToken = review.Token
			path, _ := f.s.Definition()
			action := "install"
			switch mutation {
			case "candidate":
				f.control.value.Digest = strings.Repeat("f", 64)
			case "version":
				f.control.value.Version = "0.8.99"
			case "definition":
				if err := os.WriteFile(path, []byte(f.previous+"\n<!-- changed -->"), 0600); err != nil {
					t.Fatal(err)
				}
			case "mode":
				if err := os.Chmod(path, 0644); err != nil {
					t.Fatal(err)
				}
			case "loaded-process":
				f.loaded = false
			case "wanted":
				if err := os.Remove(wantedPath(f.s.StateDir)); err != nil {
					t.Fatal(err)
				}
			case "login-preference":
				f.disabled = true
			case "action":
				action = "restart"
			}
			if _, err := f.s.transition(context.Background(), action, f.control); !errors.Is(err, ErrReviewChanged) {
				t.Fatalf("changed setup accepted: %v", err)
			}
			if f.bootouts != 0 || f.control.commits != 0 || f.control.aborts != 0 {
				t.Fatal("outdated review disturbed current service")
			}
			if _, err := os.Stat(f.s.backupPath()); !os.IsNotExist(err) {
				t.Fatal("outdated review left a replacement backup")
			}
		})
	}
}

func TestServiceReviewExplainsLegacyAndRecoveryWithoutOfferingConfirmation(t *testing.T) {
	f := transitionSetup(t, true)
	f.control.inspectError = ErrLegacyChange
	review := reviewFixture(t, f, "restart")
	if review.Available || review.Reason != "older-service" || review.Token != "" || review.Detail != "launchctl bootout "+f.s.job() {
		t.Fatalf("%+v", review)
	}
	f.control.inspectError = nil
	if err := state.SaveJSON(f.s.backupPath(), map[string]string{"id": "needs-recovery"}); err != nil {
		t.Fatal(err)
	}
	review = reviewFixture(t, f, "install")
	if review.Available || review.Reason != "recovery-required" || review.Token != "" {
		t.Fatalf("%+v", review)
	}
	if f.bootouts != 0 || f.control.commits != 0 {
		t.Fatal("blocked review changed current service")
	}
}

func TestRecoveryConfirmationPinsTheReviewedBackup(t *testing.T) {
	for _, changed := range []bool{false, true} {
		t.Run(map[bool]string{false: "unchanged", true: "changed"}[changed], func(t *testing.T) {
			f := transitionSetup(t, true)
			backup := serviceBackup{ID: "restore-review", Action: "restart", Definition: []byte(f.previous), PreviousExe: f.s.Exe, Existed: true, Mode: 0600, Wanted: true, Loaded: true, Active: true, Candidate: f.control.value}
			if err := state.SaveJSON(f.s.backupPath(), backup); err != nil {
				t.Fatal(err)
			}
			review := reviewFixture(t, f, "recover")
			if !review.Available {
				t.Fatal(review)
			}
			f.s.ReviewToken = review.Token
			if changed {
				backup.Wanted = false
				if err := state.SaveJSON(f.s.backupPath(), backup); err != nil {
					t.Fatal(err)
				}
			}
			_, err := f.s.recover(context.Background(), f.control)
			if changed {
				if !errors.Is(err, ErrReviewChanged) || f.bootouts != 0 || f.control.commits != 0 {
					t.Fatalf("changed recovery disturbed service: %v", err)
				}
			} else if err != nil {
				t.Fatalf("unchanged recovery: %v", err)
			}
		})
	}
}

func TestSampleServiceReviewDoesNotLaunchInspectOrWriteChanges(t *testing.T) {
	env, _ := fake(t)
	env.Envs[sys.SandboxEnv] = "1"
	env.RunFn = func(_ string, name string, args ...string) ([]byte, error) {
		t.Fatalf("sample review ran %s", name)
		return nil, nil
	}
	s := Local(env)
	review, err := s.Review(context.Background(), "restart")
	if err != nil || review.Available || review.Reason != "sample-workspace" {
		t.Fatalf("%+v %v", review, err)
	}
	if _, err := os.Stat(s.changePath()); !os.IsNotExist(err) {
		t.Fatal("sample review wrote change state")
	}
	if _, err := s.Review(context.Background(), "unknown"); err == nil {
		t.Fatal("unknown service action accepted")
	}
}
func TestRecoveryReviewAllowsAPartiallyRestoredDefinition(t *testing.T) {
	f := transitionSetup(t, true)
	backup := serviceBackup{ID: "partial-restore", Action: "restart", Definition: []byte(f.previous), PreviousExe: f.s.Exe, Existed: true, Mode: 0600, Wanted: true, Loaded: true, Active: true, Candidate: f.control.value}
	backup.Candidate.Exe = f.s.Exe + "-replacement"
	if err := state.SaveJSON(f.s.backupPath(), backup); err != nil {
		t.Fatal(err)
	}
	target := serviceTarget{Loaded: true, Exe: backup.Candidate.Exe}
	target.Process.PID = os.Getpid() + 100000
	review := reviewFixture(t, f, "recover", target)
	if !review.Available || review.Token == "" {
		t.Fatalf("partial recovery was blocked by the normal replacement check: %+v", review)
	}
	if f.bootouts != 0 || f.control.commits != 0 {
		t.Fatal("recovery review changed service")
	}
}
