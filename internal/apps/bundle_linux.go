//go:build linux

package apps

import (
	"os"
	"syscall"
)

func bundleChangeTime(st *syscall.Stat_t) int64 { return st.Ctim.Nano() }
func bundleDataless(os.FileInfo) bool           { return false }
func bundleRestricted(os.FileInfo) bool         { return false }
