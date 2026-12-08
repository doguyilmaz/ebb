//go:build darwin && cgo

package sys

import (
	"os"
	"path/filepath"
	"testing"
)

func TestProcessExecutableMatchesTheRunningBinary(t *testing.T) {
	exe, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	expected, err := filepath.EvalSymlinks(exe)
	if err != nil {
		t.Fatal(err)
	}
	actual, err := filepath.EvalSymlinks(processExecutable(os.Getpid()))
	if err != nil || actual != expected {
		t.Fatalf("process path mismatch: %q, %v", actual, err)
	}
	for _, pid := range []int{-1, 0, int(^uint(0) >> 1)} {
		if got := processExecutable(pid); got != "" {
			t.Fatalf("invalid process resolved: %q", got)
		}
	}
}
