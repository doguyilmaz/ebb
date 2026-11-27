package sys

import (
	"path/filepath"
	"testing"
)

func TestRealHomeHonorsEbbHome(t *testing.T) {
	dir := t.TempDir()
	t.Setenv(HomeEnv, dir+string(filepath.Separator))
	if got := Real().Home(); got != dir {
		t.Fatalf("Home() = %q, want %q", got, dir)
	}
}

func TestRealHomeFallsBackToUserHome(t *testing.T) {
	t.Setenv(HomeEnv, "")
	if Real().Home() == "" {
		t.Fatal("Home() empty")
	}
}

func TestSandboxed(t *testing.T) {
	if Sandboxed(&Fake{Envs: map[string]string{SandboxEnv: "1"}}) != true {
		t.Fatal("want sandboxed")
	}
	if Sandboxed(&Fake{}) {
		t.Fatal("want not sandboxed")
	}
}

func TestSharedLaunchAgentDirectoryLeavesOwnedHomesIsolated(t *testing.T) {
	t.Setenv(HomeEnv, "")
	t.Setenv(SandboxEnv, "")
	env := Real()
	if env.OS() == "darwin" && env.SharedLaunchAgentDirectory() != "/Library/LaunchAgents" {
		t.Fatal("the default macOS session did not use the fixed shared LaunchAgents directory")
	}
	if env.OS() == "darwin" && env.SystemLaunchDaemonDirectory() != "/Library/LaunchDaemons" {
		t.Fatal("the default macOS session did not use the fixed LaunchDaemons directory")
	}
	if env.OS() == "darwin" && env.SystemBrowserLibrary() != "/Library" {
		t.Fatal("the default macOS session did not use the fixed browser registry root")
	}
	for _, vars := range []map[string]string{{HomeEnv: t.TempDir()}, {SandboxEnv: "1"}} {
		if dir := Override(env, vars).SharedLaunchAgentDirectory(); dir != "" {
			t.Fatalf("an isolated session received a host directory: %q", dir)
		}
		if dir := Override(env, vars).SystemLaunchDaemonDirectory(); dir != "" {
			t.Fatalf("an isolated session received a host directory: %q", dir)
		}
		if dir := Override(env, vars).SystemBrowserLibrary(); dir != "" {
			t.Fatalf("an isolated session received a host registry root: %q", dir)
		}
	}
	t.Setenv(HomeEnv, t.TempDir())
	if dir := env.SharedLaunchAgentDirectory(); dir != "" {
		t.Fatalf("a real environment with an owned home read from %q", dir)
	}
	if dir := env.SystemLaunchDaemonDirectory(); dir != "" {
		t.Fatalf("a real environment with an owned home read from %q", dir)
	}
	if dir := env.SystemBrowserLibrary(); dir != "" {
		t.Fatalf("a real environment with an owned home read from %q", dir)
	}
}
