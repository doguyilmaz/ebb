//go:build !darwin && !linux

package dupes

import "syscall"

// An unsupported platform may still display matches, but cannot produce the
// file evidence required for verified duplicate removal.
func changeTime(*syscall.Stat_t) int64 { return 0 }
