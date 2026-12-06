//go:build darwin

package svc

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestMain(m *testing.M) {
	if (len(os.Args) == 7 || len(os.Args) == 9 && os.Args[7] == "--expected-review") && os.Args[1] == "daemon" && os.Args[3] == "--change-id" && os.Args[5] == "--transition-fd" {
		os.Exit(detachedWorkerFixture())
	}
	os.Exit(m.Run())
}

func detachedWorkerFixture() int {
	dir := filepath.Join(os.Getenv(sys.HomeEnv), ".local", "state", "ebb")
	lease, err := state.AdoptExclusiveLease(filepath.Join(dir, state.ServiceTransitionLock), 3)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 2
	}
	defer lease.Close()
	if len(os.Args) == 9 {
		if err := os.WriteFile(filepath.Join(dir, "fixture-review-token"), []byte(os.Args[8]), 0600); err != nil {
			return 7
		}
	}
	sid, _, errno := syscall.Syscall(syscall.SYS_GETSID, 0, 0, 0)
	if errno != 0 || int(sid) != os.Getpid() {
		return 3
	}
	change := api.ServiceChange{ID: os.Args[4], Action: os.Args[2], Phase: "verifying"}
	if err := state.SaveJSON(filepath.Join(dir, "service-change.json"), change); err != nil {
		return 4
	}
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		if _, err := os.Stat(filepath.Join(dir, "fixture-release")); err == nil {
			change.Phase = "complete"
			if err := state.SaveJSON(filepath.Join(dir, "service-change.json"), change); err != nil {
				return 5
			}
			return 0
		}
		time.Sleep(10 * time.Millisecond)
	}
	return 6
}

func TestDetachedServiceWorkerKeepsInheritedLockAndOwnsItsJournal(t *testing.T) {
	for _, token := range []string{"", strings.Repeat("a", 64)} {
		t.Run(map[bool]string{false: "unreviewed", true: "reviewed"}[token != ""], func(t *testing.T) {
			env, _ := fake(t)
			env.Envs[sys.SandboxEnv] = ""
			// A short-lived alias outside the temporary-build roots is needed because
			// the public launcher correctly refuses an ephemeral service executable.
			directory, err := os.MkdirTemp(".", ".ebb-worker-fixture-")
			if err != nil {
				t.Fatal(err)
			}
			defer os.RemoveAll(directory)
			directory, _ = filepath.Abs(directory)
			executable, err := os.Executable()
			if err != nil {
				t.Fatal(err)
			}
			alias := filepath.Join(directory, "ebb")
			if err := os.Symlink(executable, alias); err != nil {
				t.Fatal(err)
			}
			s := Service{Env: env, StateDir: sys.StateDir(env), Exe: alias, UID: os.Getuid(), ReviewToken: token}
			change, err := s.StartChange("restart")
			if err != nil {
				t.Fatal(err)
			}
			release := filepath.Join(s.StateDir, "fixture-release")
			defer os.WriteFile(release, nil, 0o600)
			deadline := time.Now().Add(5 * time.Second)
			for {
				var current api.ServiceChange
				data, _ := os.ReadFile(s.changePath())
				_ = json.Unmarshal(data, &current)
				if current.ID == change.ID && current.Phase == "verifying" {
					break
				}
				if time.Now().After(deadline) {
					log, _ := os.ReadFile(change.Log)
					t.Fatalf("detached fixture did not start: %s", log)
				}
				time.Sleep(10 * time.Millisecond)
			}
			if _, err := s.StartChange("uninstall"); err != ErrChangeBusy {
				t.Fatal("a second controller overlapped its child")
			}
			if status := s.ChangeStatus(); status.Phase != "verifying" {
				t.Fatal("parent overwrote child progress or lost inherited lock")
			}
			if token != "" {
				data, err := os.ReadFile(filepath.Join(s.StateDir, "fixture-review-token"))
				if err != nil || string(data) != token {
					t.Fatalf("review fingerprint was not handed to worker: %v", err)
				}
			}
			if err := os.WriteFile(release, nil, 0o600); err != nil {
				t.Fatal(err)
			}
			for {
				status := s.ChangeStatus()
				lease, err := state.TrySharedLease(filepath.Join(s.StateDir, state.ServiceTransitionLock))
				if lease != nil {
					lease.Close()
				}
				if status.Phase == "complete" && err == nil {
					break
				}
				if time.Now().After(deadline) {
					t.Fatal("detached fixture did not finish and release ownership")
				}
				time.Sleep(10 * time.Millisecond)
			}
		})
	}
}
