//go:build darwin || linux

package state

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
	"time"
)

func TestSharedWorkLeaseAndTransferredControllerKeepOwnership(t *testing.T) {
	if path := os.Getenv("EBB_TEST_TRANSFER_LEASE"); path != "" {
		lease, err := AdoptExclusiveLease(path, 3)
		if err != nil {
			os.Exit(18)
		}
		fmt.Fprintln(os.Stdout, "ready")
		_, _ = os.Stdin.Read(make([]byte, 1))
		lease.Close()
		os.Exit(0)
	}
	path := filepath.Join(t.TempDir(), ServiceTransitionLock)
	first, err := TrySharedLease(path)
	if err != nil {
		t.Fatal(err)
	}
	second, err := TrySharedLease(path)
	if err != nil {
		first.Close()
		t.Fatal(err)
	}
	if exclusive, err := TryLease(path); !errors.Is(err, ErrLeaseBusy) {
		if exclusive != nil {
			exclusive.Close()
		}
		t.Fatal("controller entered active shared work")
	}
	first.Close()
	second.Close()
	controller, err := TryLease(path)
	if err != nil {
		t.Fatal(err)
	}
	defer controller.Close()
	childFile, err := controller.ChildFile()
	if err != nil {
		t.Fatal(err)
	}
	defer childFile.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	child := exec.CommandContext(ctx, os.Args[0], "-test.run=^TestSharedWorkLeaseAndTransferredControllerKeepOwnership$")
	child.Env = []string{"EBB_TEST_TRANSFER_LEASE=" + path}
	child.ExtraFiles = []*os.File{childFile}
	input, err := child.StdinPipe()
	if err != nil {
		t.Fatal(err)
	}
	output, err := child.StdoutPipe()
	if err != nil {
		input.Close()
		t.Fatal(err)
	}
	if err := child.Start(); err != nil {
		t.Fatal(err)
	}
	ready, err := bufio.NewReader(output).ReadString('\n')
	if err != nil || ready != "ready\n" {
		input.Close()
		child.Wait()
		t.Fatal("child did not adopt transition ownership")
	}
	childFile.Close()
	controller.Close()
	if access, err := TrySharedLease(path); !errors.Is(err, ErrLeaseBusy) {
		if access != nil {
			access.Close()
		}
		t.Error("parent close created a gap in child ownership")
	}
	input.Write([]byte{'\n'})
	input.Close()
	if err := child.Wait(); err != nil {
		t.Fatal(err)
	}
	if access, err := TrySharedLease(path); err != nil {
		t.Fatal("controller exit retained work exclusion")
	} else {
		access.Close()
	}
}
