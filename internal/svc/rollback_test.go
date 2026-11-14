package svc

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestFailedBootstrapRestoresThePriorDefinition(t *testing.T) {
	env, _ := fake(t)
	env.Envs[sys.SandboxEnv] = ""
	env.RunFn = func(_ string, name string, args ...string) ([]byte, error) {
		if name == "/bin/sh" {
			return []byte(`{"version":"0.8.7","os":"darwin","arch":"arm64","capabilities":["service-transition-v1"]}`), nil
		}
		if name == "launchctl" && args[0] == "list" {
			return nil, serviceMissing{}
		}
		if name == "launchctl" && args[0] == "bootstrap" {
			return nil, errors.New("fixture bootstrap refusal")
		}
		if name == "launchctl" && args[0] == "print" {
			return nil, errors.New("fixture unloaded job")
		}
		return nil, nil
	}
	s := Service{Env: env, StateDir: sys.StateDir(env), Exe: "/bin/sh", UID: 501}
	path, candidate := s.Definition()
	previous := strings.Replace(candidate, "<key>RunAtLoad</key><true/>", "<key>RunAtLoad</key><false/>", 1)
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(previous), 0o644); err != nil {
		t.Fatal(err)
	}
	if _, err := s.Restart(context.Background()); err == nil {
		t.Fatal("fixture bootstrap unexpectedly succeeded")
	}
	if after, err := os.ReadFile(path); err != nil || string(after) != previous {
		t.Fatal("failed bootstrap left the replacement definition installed")
	}
}

type serviceMissing struct{}

func (serviceMissing) Error() string { return "fixture unloaded job" }
func (serviceMissing) ExitCode() int { return 113 }
