//go:build !darwin

package clean

import (
	"context"
	"syscall"
)

func checkTrashStorage(context.Context, string) error { return nil }
func offlineTrashEntry(*syscall.Stat_t) bool          { return false }
