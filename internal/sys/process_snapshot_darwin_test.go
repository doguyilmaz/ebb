//go:build darwin && cgo

package sys

import (
	"bufio"
	"context"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
	"time"
)

func TestOwnedNativeProcessFixture(t *testing.T) {
	if os.Getenv("EBB_OWNED_PROCESS_FIXTURE") != "1" {
		return
	}
	fmt.Println("ready")
	_, _ = io.Copy(io.Discard, os.Stdin)
	os.Exit(0)
}

func TestNativeProcessSnapshotDistinguishesOwnedIdenticalExecutables(t *testing.T) {
	executable, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	data, err := os.ReadFile(executable)
	if err != nil {
		t.Fatal(err)
	}
	var commands []*exec.Cmd
	for _, name := range []string{"First.app", "Second.app"} {
		path := filepath.Join(t.TempDir(), name, "Contents", "MacOS", "Electron")
		if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, data, 0700); err != nil {
			t.Fatal(err)
		}
		ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
		t.Cleanup(cancel)
		cmd := exec.CommandContext(ctx, path, "-test.run=^TestOwnedNativeProcessFixture$")
		cmd.Env = []string{"EBB_OWNED_PROCESS_FIXTURE=1"}
		input, err := cmd.StdinPipe()
		if err != nil {
			t.Fatal(err)
		}
		output, err := cmd.StdoutPipe()
		if err != nil {
			t.Fatal(err)
		}
		if err := cmd.Start(); err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _ = cmd.Process.Kill(); _ = cmd.Wait() })
		t.Cleanup(func() { _ = input.Close() })
		if line, err := bufio.NewReader(output).ReadString('\n'); err != nil || line != "ready\n" {
			t.Fatalf("owned child readiness: %q %v", line, err)
		}
		commands = append(commands, cmd)
	}
	// proc_pidpath is the direct discovery result; no sleeps/name probes.
	first, ok := ProcessAt(commands[0].Process.Pid)
	if !ok {
		t.Fatal("first owned image unreadable")
	}
	second, ok := ProcessAt(commands[1].Process.Pid)
	if !ok {
		t.Fatal("second owned image unreadable")
	}
	if first.Executable == second.Executable || filepath.Base(first.Executable) != filepath.Base(second.Executable) {
		t.Fatal("fixture executable identity mismatch")
	}
	buffer := make([]byte, 4096)
	kept := processExecutableInto(first.PID, buffer)
	current := processExecutableInto(os.Getpid(), buffer)
	if kept != first.Executable || current != processExecutable(os.Getpid()) {
		t.Fatal("reused path buffer changed a prior value or retained a path suffix")
	}
	// Exercise the native mapping fallback on our own image, then unlink only
	// its test-owned executable while the child still holds it mapped.
	images, err := processExecutableMappings(context.Background(), first.PID)
	if err != nil {
		t.Fatal(err)
	}
	foundImage := false
	for _, path := range images {
		if path == first.Executable {
			foundImage = true
		}
	}
	if !foundImage {
		t.Fatal("owned executable absent from executable mappings")
	}
	if err := os.Remove(first.Executable); err != nil {
		t.Fatal(err)
	}
	list, err := Processes(context.Background(), Real())
	if err != nil {
		t.Fatal(err)
	}
	for _, want := range []ProcessIdentity{first, second} {
		found := false
		for _, got := range list {
			if got == want {
				found = true
				break
			}
		}
		if !found {
			t.Fatal("owned executable absent from native inventory")
		}
	}
	watcher, err := observeProcessTransition(first.PID)
	if err != nil {
		t.Fatal(err)
	}
	defer watcher.close()
	if err := commands[0].Process.Kill(); err != nil {
		t.Fatal(err)
	}
	if exited, err := watcher.wait(context.Background(), time.Second); err != nil || !exited {
		t.Fatal("owned process exit notification missing", err)
	}
	_ = commands[0].Wait()
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := Processes(ctx, Real()); err == nil {
		t.Fatal("cancelled native inventory continued")
	}
}

func BenchmarkNativeCurrentAccountProcessSnapshot(b *testing.B) {
	b.ReportAllocs()
	for n := 0; n < b.N; n++ {
		if _, err := Processes(context.Background(), Real()); err != nil {
			b.Fatal(err)
		}
	}
}
