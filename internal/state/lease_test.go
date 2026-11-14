//go:build darwin || linux

package state

import (
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"syscall"
	"testing"
)

func TestLeaseIsExclusiveAcrossProcessesAndReusableAfterExit(t *testing.T) {
	if path := os.Getenv("EBB_TEST_STATE_LEASE"); path != "" {
		lease, err := TryLease(path)
		if errors.Is(err, ErrLeaseBusy) {
			os.Exit(17)
		}
		if err != nil {
			os.Exit(18)
		}
		_ = lease
		// Exit without Close: the OS must release the lease after process death.
		os.Exit(0)
	}
	path := filepath.Join(t.TempDir(), "operation.lock")
	lease, err := TryLease(path)
	if err != nil {
		t.Fatal(err)
	}
	defer lease.Close()
	run := func() error {
		command := exec.Command(os.Args[0], "-test.run=^TestLeaseIsExclusiveAcrossProcessesAndReusableAfterExit$")
		command.Env = []string{"EBB_TEST_STATE_LEASE=" + path}
		return command.Run()
	}
	var exit *exec.ExitError
	if err := run(); !errors.As(err, &exit) || exit.ExitCode() != 17 {
		t.Fatalf("child did not see held lease: %v", err)
	}
	if err := lease.Close(); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(path); err != nil {
		t.Fatal("releasing a lease must retain its file")
	}
	if err := run(); err != nil {
		t.Fatalf("child could not reuse released lease: %v", err)
	}
	if again, err := TryLease(path); err != nil {
		t.Fatalf("child exit retained ownership: %v", err)
	} else {
		again.Close()
	}
}

func TestLeaseRefusesSpecialAndRedirectedFilesWithoutBlocking(t *testing.T) {
	for _, kind := range []string{"symlink", "fifo", "directory", "hardlink", "public"} {
		t.Run(kind, func(t *testing.T) {
			dir := t.TempDir()
			path := filepath.Join(dir, "operation.lock")
			switch kind {
			case "symlink":
				if err := os.Symlink(filepath.Join(dir, "elsewhere"), path); err != nil {
					t.Fatal(err)
				}
			case "fifo":
				if err := syscall.Mkfifo(path, 0o600); err != nil {
					t.Fatal(err)
				}
			case "directory":
				if err := os.Mkdir(path, 0o700); err != nil {
					t.Fatal(err)
				}
			case "hardlink":
				original := filepath.Join(dir, "original")
				if err := os.WriteFile(original, nil, 0o600); err != nil {
					t.Fatal(err)
				}
				if err := os.Link(original, path); err != nil {
					t.Fatal(err)
				}
			case "public":
				if err := os.WriteFile(path, nil, 0o644); err != nil {
					t.Fatal(err)
				}
				if err := os.Chmod(path, 0o644); err != nil {
					t.Fatal(err)
				}
			}
			lease, err := TryLease(path)
			if lease != nil {
				lease.Close()
			}
			if err == nil {
				t.Fatalf("accepted %s lock file", kind)
			}
		})
	}
}
