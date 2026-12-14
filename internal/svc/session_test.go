package svc

import (
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func sessionSetup(t *testing.T, loaded bool) *transitionFixture {
	t.Helper()
	f := transitionSetup(t, loaded)
	path, content := f.s.Definition()
	f.previous = content
	if err := state.WriteAtomic(path, []byte(content), 0o600); err != nil {
		t.Fatal(err)
	}
	return f
}

func TestStopStartPreserveTheInstalledService(t *testing.T) {
	f := sessionSetup(t, true)
	path, _ := f.s.Definition()
	before, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	for _, action := range []string{"stop", "stop", "start", "start"} {
		if _, err := f.s.transition(t.Context(), action, f.control); err != nil {
			t.Fatal(err)
		}
		st := f.s.Read()
		if !st.Installed || !f.s.Wanted() || st.Paused != (action == "stop") || f.loaded == st.Paused || f.disabled {
			t.Fatalf("incorrect service state after %s", action)
		}
		if st.Change == nil || st.Change.Phase != "complete" || st.Change.Action != action {
			t.Fatalf("unexpected status: %+v", st.Change)
		}
		after, err := os.Stat(path)
		if err != nil || !os.SameFile(before, after) || !f.s.Current() {
			t.Fatal("installed definition replaced")
		}
	}
	if f.bootouts != 1 || f.bootstraps != 1 || f.control.commits != 1 || f.control.verifies != 1 {
		t.Fatal("repeated session commands changed the service")
	}
}

func TestTemporaryStopHonorsWorkAndServiceOwnership(t *testing.T) {
	for _, reason := range []string{"busy", "handoff", "legacy", "self", "changed", "edited", "missing"} {
		t.Run(reason, func(t *testing.T) {
			f := sessionSetup(t, true)
			path, _ := f.s.Definition()
			switch reason {
			case "busy":
				lease, err := state.TrySharedLease(filepath.Join(f.s.StateDir, state.ServiceTransitionLock))
				if err != nil {
					t.Fatal(err)
				}
				defer lease.Close()
			case "handoff":
				f.control.prepareError = ErrChangeBusy
			case "legacy":
				f.control.inspectError = ErrLegacyChange
			case "self":
				f.control.self = true
			case "changed":
				f.control.prepareHook = func() { f.control.self = true }
			case "edited":
				f.control.prepareHook = func() {
					if err := os.WriteFile(path, []byte("edited"), 0o600); err != nil {
						t.Fatal(err)
					}
				}
			case "missing":
				if err := os.Remove(path); err != nil {
					t.Fatal(err)
				}
			}
			if _, err := f.s.transition(t.Context(), "stop", f.control); err == nil || !f.loaded || f.bootouts != 0 || f.s.Paused() || f.control.commits != 0 {
				t.Fatalf("unsafe stop: %v", err)
			}
		})
	}
}

func TestPausedServiceIsNotAutomaticallyReinstalled(t *testing.T) {
	f := sessionSetup(t, true)
	if _, err := f.s.transition(t.Context(), "stop", f.control); err != nil {
		t.Fatal(err)
	}
	if healed, err := f.s.Heal(t.Context()); healed || err != nil {
		t.Fatalf("heal: %v, %v", healed, err)
	}
	automatic := f.s
	automatic.Automatic = true
	for _, action := range []string{"install", "restart"} {
		if _, err := automatic.transition(t.Context(), action, f.control); !errors.Is(err, ErrPaused) {
			t.Fatal(err)
		}
	}
	if f.loaded || f.bootstraps != 0 || !f.s.Paused() {
		t.Fatal("resumed during automatic repair")
	}
	lease, err := f.s.claimTransition()
	if err != nil {
		t.Fatal(err)
	}
	err = f.s.OnDaemonLaunch()
	lease.Close()
	if err != nil || !f.s.Paused() {
		t.Fatal("unverified controller start cleared pause")
	}
	if err := f.s.OnDaemonLaunch(); err != nil || f.s.Paused() {
		t.Fatal("login did not clear pause")
	}
}

func TestResumeRefusesChangedOrDisabledSetupAndKeepsFailedPause(t *testing.T) {
	for _, reason := range []string{"disabled", "changed", "missing", "bootstrap", "verify"} {
		t.Run(reason, func(t *testing.T) {
			f := sessionSetup(t, false)
			if _, err := f.s.transition(t.Context(), "stop", f.control); err != nil {
				t.Fatal(err)
			}
			path, def := f.s.Definition()
			switch reason {
			case "disabled":
				f.disabled = true
			case "changed":
				if err := os.WriteFile(path, []byte(strings.Replace(def, "<true/>", "<false/>", 1)), 0o600); err != nil {
					t.Fatal(err)
				}
			case "missing":
				if err := os.Remove(path); err != nil {
					t.Fatal(err)
				}
			case "bootstrap":
				f.bootstrapFailures = 1
			case "verify":
				f.control.verifyError = errors.New("unverified")
			}
			if _, err := f.s.transition(t.Context(), "start", f.control); err == nil || !f.s.Paused() || f.disabled != (reason == "disabled") || f.bootouts != 0 {
				t.Fatalf("unexpected resume: %v", err)
			}
			if reason != "verify" && reason != "bootstrap" && f.bootstraps != 0 {
				t.Fatal("started an unverified definition")
			}
		})
	}
}

func TestSandboxDoesNotControlLiveSession(t *testing.T) {
	env, ran := fake(t)
	s := Local(env)
	for _, cmd := range []func() error{
		func() error { _, err := s.Start(t.Context()); return err },
		func() error { _, err := s.Stop(t.Context()); return err },
	} {
		if err := cmd(); !errors.Is(err, sys.ErrSandbox) || len(*ran) > 0 {
			t.Fatal(err)
		}
	}
}
