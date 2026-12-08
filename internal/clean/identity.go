package clean

import (
	"fmt"
	"os"
	"syscall"
)

// trashIdentity records the object after it reaches the Trash. Contents may
// legitimately change; a different directory entry must not reuse its receipt.
func trashIdentity(path string) (string, error) {
	fi, err := os.Lstat(path)
	if err != nil {
		return "", err
	}
	return identityForInfo(fi)
}

func identityForInfo(fi os.FileInfo) (string, error) {
	st, ok := fi.Sys().(*syscall.Stat_t)
	if !ok {
		return "", fmt.Errorf("file identity unavailable for %s", fi.Name())
	}
	return objectIdentity(st), nil
}
