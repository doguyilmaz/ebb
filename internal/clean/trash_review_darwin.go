package clean

import (
	"context"
	"syscall"

	"github.com/doguyilmaz/ebb/internal/walk"
	"golang.org/x/sys/unix"
)

func checkTrashStorage(ctx context.Context, path string) error {
	// Observation also sets the process policy against materializing offline
	// files before we open the Trash or any of its subdirectories.
	location, err := walk.ObserveStorageFolder(ctx, path)
	if err != nil {
		return err
	}
	if location.Dataless || location.SyncRoot {
		return walk.ErrStorageMetadataUnavailable
	}
	return nil
}

func offlineTrashEntry(stat *syscall.Stat_t) bool {
	return stat.Flags&unix.SF_DATALESS != 0
}
