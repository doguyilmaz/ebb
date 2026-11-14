//go:build darwin && cgo

package sys

import (
	"os"
	"testing"
)

func TestProcessIdentityIncludesKernelBirthAndOwner(t *testing.T) {
	identity, present := ProcessAt(os.Getpid())
	if !present || identity.PID != os.Getpid() || identity.Started == 0 || identity.UID != uint32(os.Getuid()) || identity.Executable == "" {
		t.Fatal("current process identity incomplete")
	}
	if repeated, ok := ProcessAt(os.Getpid()); !ok || repeated != identity {
		t.Fatal("unchanged process identity is unstable")
	}
	for _, pid := range []int{-1, 0, 1 << 32} {
		if _, ok := ProcessAt(pid); ok {
			t.Fatal("invalid process identity accepted")
		}
	}
}
