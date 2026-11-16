//go:build darwin

package dupes

import (
	"os"
	"path/filepath"
	"syscall"
	"testing"
)

type policyFileInfo struct {
	os.FileInfo
	native syscall.Stat_t
}

func (info policyFileInfo) Sys() any { return &info.native }

func TestContentReadPolicyIsRequiredAndDatalessMetadataIsRefused(t *testing.T) {
	if err := PrepareContentReads(); err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(t.TempDir(), "local")
	write(t, path, []byte("owned fixture"))
	info, err := os.Lstat(path)
	if err != nil {
		t.Fatal(err)
	}
	native := *info.Sys().(*syscall.Stat_t)
	if !locallyAvailable(policyFileInfo{info, native}) {
		t.Fatal("local metadata rejected")
	}
	native.Flags |= 0x40000000
	if locallyAvailable(policyFileInfo{info, native}) {
		t.Fatal("SF_DATALESS accepted for a content read")
	}
}
