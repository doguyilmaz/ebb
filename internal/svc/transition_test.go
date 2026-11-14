package svc

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

type transitionFixture struct {
	t                 *testing.T
	s                 Service
	env               *sys.Fake
	control           *fixtureControl
	previous          string
	loaded            bool
	disabled          bool
	bootstrapFailures int
	bootstraps        int
	bootouts          int
}

type fixtureControl struct {
	fixture      *transitionFixture
	value        serviceCandidate
	inspectError error
	prepareError error
	verifyError  error
	prepareHook  func()
	commitHook   func()
	aborts       int
	commits      int
	verifies     int
	self         bool
}

func transitionSetup(t *testing.T, loaded bool) *transitionFixture {
	t.Helper()
	env, _ := fake(t)
	env.Envs[sys.SandboxEnv] = ""
	exe := filepath.Join(t.TempDir(), "candidate")
	if err := os.WriteFile(exe, []byte("owned candidate fixture"), 0o700); err != nil {
		t.Fatal(err)
	}
	f := &transitionFixture{t: t, env: env, loaded: loaded}
	f.s = Service{Env: env, StateDir: sys.StateDir(env), Exe: exe, UID: os.Getuid()}
	path, content := f.s.Definition()
	f.previous = strings.Replace(content, "<key>RunAtLoad</key><true/>", "<key>RunAtLoad</key><false/>", 1)
	if err := state.WriteAtomic(path, []byte(f.previous), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := state.WriteAtomic(wantedPath(f.s.StateDir), nil, 0o600); err != nil {
		t.Fatal(err)
	}
	digest, err := fileDigest(exe)
	if err != nil {
		t.Fatal(err)
	}
	f.control = &fixtureControl{fixture: f, value: serviceCandidate{Exe: exe, Digest: digest, ServiceCandidate: api.ServiceCandidate{Version: "0.8.7", OS: "darwin", Arch: "arm64", Capabilities: []string{state.ServiceTransitionCapability}}}}
	env.RunFn = func(_ string, name string, args ...string) ([]byte, error) {
		f.assertHeld()
		if name != "launchctl" {
			t.Fatalf("unexpected external tool %s", name)
		}
		switch args[0] {
		case "print-disabled":
			if f.disabled {
				return []byte(`"com.doguyilmaz.ebb" => disabled`), nil
			}
			return nil, nil
		case "bootout":
			f.bootouts++
			f.loaded = false
			if f.bootstraps == 0 {
				if data, _ := os.ReadFile(path); string(data) != f.previous {
					t.Error("active definition changed before old service stopped")
				}
			}
		case "bootstrap":
			f.bootstraps++
			if f.disabled {
				return nil, errors.New("fixture label is disabled")
			}
			if f.bootstrapFailures > 0 {
				f.bootstrapFailures--
				return nil, errors.New("fixture bootstrap failed")
			}
			f.loaded = true
		case "enable":
			f.disabled = false
		case "disable":
			f.disabled = true
		default:
			t.Fatalf("unexpected launchctl operation %s", args[0])
		}
		return nil, nil
	}
	return f
}

func (f *transitionFixture) assertHeld() {
	f.t.Helper()
	lease, err := state.TrySharedLease(filepath.Join(f.s.StateDir, state.ServiceTransitionLock))
	if lease != nil {
		lease.Close()
	}
	if !errors.Is(err, state.ErrLeaseBusy) {
		f.t.Fatal("service change released work exclusion before finishing")
	}
}
func (c *fixtureControl) candidate(context.Context) (serviceCandidate, error) {
	c.fixture.assertHeld()
	return c.value, nil
}
func (c *fixtureControl) inspect(context.Context) (serviceTarget, error) {
	if c.inspectError != nil {
		return serviceTarget{}, c.inspectError
	}
	target := serviceTarget{Loaded: c.fixture.loaded}
	if target.Loaded {
		target.Process.PID = os.Getpid() + 100000
		if c.self {
			target.Process.PID = os.Getpid()
		}
	}
	return target, nil
}
func (c *fixtureControl) prepare(context.Context, serviceTarget) (string, error) {
	if c.prepareHook != nil {
		c.prepareHook()
	}
	return "fixture-ticket", c.prepareError
}
func (c *fixtureControl) abort(context.Context, serviceTarget, string) error { c.aborts++; return nil }
func (c *fixtureControl) commit(context.Context, serviceTarget, string) error {
	c.commits++
	if c.commitHook != nil {
		c.commitHook()
	}
	return nil
}
func (c *fixtureControl) stopped(context.Context, serviceTarget) error {
	if c.fixture.loaded {
		return errors.New("fixture service still loaded")
	}
	return nil
}
func (c *fixtureControl) verify(_ context.Context, candidate serviceCandidate) error {
	c.verifies++
	if c.verifies == 1 && c.verifyError != nil {
		return c.verifyError
	}
	return nil
}
func (c *fixtureControl) restoreCandidate(_ context.Context, path string) (serviceCandidate, error) {
	value := c.value
	value.Exe = path
	return value, nil
}
func (c *fixtureControl) safeToUnload(context.Context, serviceCandidate) error { return nil }
func (c *fixtureControl) resume(serviceBackup)                                 {}

func TestServiceTransitionStagesStopsAndVerifies(t *testing.T) {
	for _, action := range []string{"install", "restart", "uninstall"} {
		t.Run(action, func(t *testing.T) {
			f := transitionSetup(t, true)
			if _, err := f.s.transition(context.Background(), action, f.control); err != nil {
				t.Fatal(err)
			}
			path, want := f.s.Definition()
			if action == "uninstall" {
				if f.s.Installed() || f.s.Wanted() || f.loaded {
					t.Fatal("uninstall left service active")
				}
			} else {
				if data, _ := os.ReadFile(path); string(data) != want || !f.loaded || !f.s.Wanted() {
					t.Fatal("verified replacement not installed")
				}
				if f.control.verifies != 1 {
					t.Fatal("replacement was not verified")
				}
			}
			if f.bootouts != 1 || f.control.commits != 1 {
				t.Fatal("previous owner was not closed before replacement")
			}
			if _, err := os.Stat(f.s.backupPath()); !os.IsNotExist(err) {
				t.Fatal("successful change retained recovery backup")
			}
			if status := f.s.ChangeStatus(); status == nil || status.Phase != "complete" || status.Error != "" {
				t.Fatal("verified change not reported complete")
			}
		})
	}
}

func TestServiceTransitionRefusesBusyLegacyAndSelfBeforeStop(t *testing.T) {
	for _, reason := range []string{"pending-review", "legacy", "self", "busy"} {
		t.Run(reason, func(t *testing.T) {
			f := transitionSetup(t, true)
			var held *state.Lease
			switch reason {
			case "pending-review":
				f.control.prepareError = errors.New("pending fixture review")
			case "legacy":
				f.control.inspectError = ErrLegacyChange
			case "self":
				f.control.self = true
			case "busy":
				held, _ = state.TrySharedLease(filepath.Join(f.s.StateDir, state.ServiceTransitionLock))
				defer held.Close()
			}
			if _, err := f.s.transition(context.Background(), "restart", f.control); err == nil {
				t.Fatal("unsafe transition accepted")
			}
			path, _ := f.s.Definition()
			if data, _ := os.ReadFile(path); string(data) != f.previous || !f.loaded || f.bootouts != 0 || f.bootstraps != 0 {
				t.Fatal("refused change disturbed previous service")
			}
		})
	}
}

func TestServiceTransitionRestoresAfterStartVerificationOrCancellationFailure(t *testing.T) {
	for _, failure := range []string{"bootstrap", "verification", "cancel-after-commit"} {
		t.Run(failure, func(t *testing.T) {
			f := transitionSetup(t, true)
			ctx, cancel := context.WithCancel(context.Background())
			defer cancel()
			switch failure {
			case "bootstrap":
				f.bootstrapFailures = 1
			case "verification":
				f.control.verifyError = errors.New("fixture wrong new engine")
			case "cancel-after-commit":
				f.control.commitHook = cancel
			}
			if _, err := f.s.transition(ctx, "restart", f.control); err == nil {
				t.Fatal("fixture failure was reported as success")
			}
			path, _ := f.s.Definition()
			if data, _ := os.ReadFile(path); string(data) != f.previous || !f.loaded || !f.s.Wanted() {
				t.Fatal("prior definition and launch state not restored")
			}
			if status := f.s.ChangeStatus(); status == nil || status.Phase != "restored" || status.Recovery || status.Error == "" {
				t.Fatal("restored failure not accurately reported")
			}
			if _, err := os.Stat(f.s.backupPath()); !os.IsNotExist(err) {
				t.Fatal("completed rollback retained backup")
			}
		})
	}
}

func TestServiceTransitionKeepsBackupIfRecoveryCannotStart(t *testing.T) {
	f := transitionSetup(t, true)
	f.bootstrapFailures = 2
	if _, err := f.s.transition(context.Background(), "restart", f.control); err == nil {
		t.Fatal("failed recovery was hidden")
	}
	if status := f.s.ChangeStatus(); status == nil || !status.Recovery || status.Phase != "failed" {
		t.Fatal("recovery requirement missing")
	}
	var backup serviceBackup
	if err := state.LoadJSON(f.s.backupPath(), &backup); err != nil || string(backup.Definition) != f.previous {
		t.Fatal("recovery backup was lost")
	}
	count := f.bootouts
	if _, err := f.s.transition(context.Background(), "restart", f.control); !errors.Is(err, ErrRecoveryRequired) || f.bootouts != count {
		t.Fatal("new change overwrote unfinished recovery")
	}
}

func TestServiceTransitionRejectsCandidateChangeBeforeCommit(t *testing.T) {
	f := transitionSetup(t, true)
	f.control.prepareHook = func() {
		if err := os.WriteFile(f.s.Exe, []byte("changed candidate"), 0o700); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := f.s.transition(context.Background(), "restart", f.control); err == nil {
		t.Fatal("changed candidate accepted")
	}
	if f.bootouts != 0 || f.control.commits != 0 || f.control.aborts != 1 {
		t.Fatal("candidate refusal did not abort preparation")
	}
	if _, err := os.Stat(f.s.backupPath()); !os.IsNotExist(err) {
		t.Fatal("untouched change retained a backup")
	}
}

func TestServiceTransitionPreservesLoginChoiceAndCancelsBeforeStop(t *testing.T) {
	t.Run("loaded disabled job is restored before disabling", func(t *testing.T) {
		f := transitionSetup(t, true)
		f.disabled, f.bootstrapFailures = true, 1
		if _, err := f.s.transition(context.Background(), "install", f.control); err == nil {
			t.Fatal("fixture failed start was hidden")
		}
		if !f.disabled || !f.loaded || f.s.ChangeStatus().Phase != "restored" {
			t.Fatal("loaded job and disabled preference were not both restored")
		}
	})
	t.Run("failed install restores disabled", func(t *testing.T) {
		f := transitionSetup(t, false)
		f.disabled = true
		f.bootstrapFailures = 1
		if _, err := f.s.transition(context.Background(), "install", f.control); err == nil || !f.disabled {
			t.Fatal("failed install changed login preference")
		}
	})
	t.Run("restart leaves disabled", func(t *testing.T) {
		f := transitionSetup(t, true)
		f.disabled = true
		if _, err := f.s.transition(context.Background(), "restart", f.control); err == nil || f.bootouts != 0 || !f.disabled {
			t.Fatal("restart turned on a disabled service")
		}
	})
	t.Run("cancel preparation", func(t *testing.T) {
		f := transitionSetup(t, true)
		ctx, cancel := context.WithCancel(context.Background())
		defer cancel()
		f.control.prepareHook = cancel
		if _, err := f.s.transition(ctx, "restart", f.control); !errors.Is(err, context.Canceled) || f.bootouts != 0 || f.control.aborts != 1 {
			t.Fatal("cancelled preparation disturbed service")
		}
	})
}

func TestServiceRecoveryRetriesRetainedBackup(t *testing.T) {
	f := transitionSetup(t, true)
	f.bootstrapFailures = 2
	if _, err := f.s.transition(context.Background(), "restart", f.control); err == nil {
		t.Fatal("fixture recovery should fail initially")
	}
	if _, err := f.s.recover(context.Background(), f.control); err != nil {
		t.Fatal(err)
	}
	path, _ := f.s.Definition()
	if data, _ := os.ReadFile(path); string(data) != f.previous || !f.loaded || !f.s.Wanted() {
		t.Fatal("retry did not restore saved setup")
	}
	status := f.s.ChangeStatus()
	if status == nil || status.Action != "recover" || status.Phase != "complete" || status.Recovery {
		t.Fatal("completed recovery misreported")
	}
	if _, err := os.Stat(f.s.backupPath()); !os.IsNotExist(err) {
		t.Fatal("successful recovery retained backup")
	}
}

func TestServiceRecoveryRefusesPendingLegacyAndInvalidBackup(t *testing.T) {
	for _, reason := range []string{"pending", "legacy", "public-backup", "symlink-backup"} {
		t.Run(reason, func(t *testing.T) {
			f := transitionSetup(t, true)
			f.bootstrapFailures = 2
			if _, err := f.s.transition(context.Background(), "restart", f.control); err == nil {
				t.Fatal("fixture recovery should fail initially")
			}
			switch reason {
			case "pending":
				f.control.prepareError = errors.New("pending fixture review")
			case "legacy":
				f.control.inspectError = ErrLegacyChange
			case "public-backup":
				if err := os.Chmod(f.s.backupPath(), 0o644); err != nil {
					t.Fatal(err)
				}
			case "symlink-backup":
				other := filepath.Join(t.TempDir(), "saved")
				if err := os.Rename(f.s.backupPath(), other); err != nil {
					t.Fatal(err)
				}
				if err := os.Symlink(other, f.s.backupPath()); err != nil {
					t.Fatal(err)
				}
			}
			count := f.bootouts
			if _, err := f.s.recover(context.Background(), f.control); err == nil {
				t.Fatal("unsafe recovery accepted")
			}
			if f.bootouts != count || f.s.ChangeStatus().Recovery != true {
				t.Fatal("refusal disturbed service or lost recovery state")
			}
			if _, err := os.Lstat(f.s.backupPath()); err != nil {
				t.Fatal("recovery backup lost")
			}
		})
	}
}

func TestServiceChangeStatusDetectsInterruptedControllerUnderItsLease(t *testing.T) {
	f := transitionSetup(t, false)
	progress := api.ServiceChange{ID: "fixture", Action: "restart", Phase: "restoring"}
	if err := state.SaveJSON(f.s.changePath(), progress); err != nil {
		t.Fatal(err)
	}
	if err := state.SaveJSON(f.s.backupPath(), serviceBackup{}); err != nil {
		t.Fatal(err)
	}
	held, err := state.TryLease(filepath.Join(f.s.StateDir, state.ServiceTransitionLock))
	if err != nil {
		t.Fatal(err)
	}
	if status := f.s.ChangeStatus(); status.Phase != "restoring" {
		t.Fatal("live controller reported interrupted")
	}
	held.Close()
	if status := f.s.ChangeStatus(); status.Phase != "failed" || !status.Recovery {
		t.Fatal("lost controller did not offer recovery")
	}
}

func TestServiceJournalFailureBeforeCommitDoesNotRestartTheLiveService(t *testing.T) {
	f := transitionSetup(t, true)
	f.control.prepareHook = func() {
		if err := os.Remove(f.s.changePath()); err != nil {
			t.Fatal(err)
		}
		if err := os.Mkdir(f.s.changePath(), 0o700); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := f.s.transition(context.Background(), "restart", f.control); err == nil {
		t.Fatal("journal write failure hidden")
	}
	if !f.loaded || f.bootouts != 0 || f.bootstraps != 0 || f.control.commits != 0 || f.control.aborts != 1 {
		t.Fatal("a pre-commit journal failure disturbed the active service")
	}
}
