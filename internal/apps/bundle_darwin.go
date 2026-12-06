//go:build darwin

package apps

import (
	"os"
	"syscall"
)

func bundleChangeTime(st *syscall.Stat_t) int64 { return st.Ctimespec.Nano() }
func bundleDataless(info os.FileInfo) bool {
	st, ok := info.Sys().(*syscall.Stat_t)
	return ok && st.Flags&0x40000000 != 0
}

func bundleRestricted(info os.FileInfo) bool {
	st, ok := info.Sys().(*syscall.Stat_t)
	return !ok || st.Flags&(0x00020000|0x00080000) != 0 // SF_IMMUTABLE | SF_RESTRICTED
}
