package volume

import (
	"context"
	"math"
	"syscall"

	"github.com/doguyilmaz/ebb/internal/fsevents"
)

// ReadCurrent reads filesystem counters from a pinned directory descriptor.
// No diskutil, tmutil, folder enumeration or file contents are involved.
// An absent/reset history identity fails closed instead of reporting another
// volume after disconnection, a mount replacement or a changed root symlink.
func ReadCurrent(ctx context.Context, root, historyUUID string) (CurrentCapacity, error) {
	if err := ctx.Err(); err != nil {
		return CurrentCapacity{}, err
	}
	if historyUUID == "" {
		return CurrentCapacity{}, ErrCurrentUnavailable
	}
	fd, err := syscall.Open(root, syscall.O_RDONLY|syscall.O_DIRECTORY|syscall.O_NOFOLLOW|syscall.O_NONBLOCK|syscall.O_CLOEXEC, 0)
	if err != nil {
		return CurrentCapacity{}, ErrCurrentUnavailable
	}
	defer syscall.Close(fd)
	var identity syscall.Stat_t
	var counters syscall.Statfs_t
	if syscall.Fstat(fd, &identity) != nil || syscall.Fstatfs(fd, &counters) != nil {
		return CurrentCapacity{}, ErrCurrentUnavailable
	}
	if fsevents.DeviceUUID(identity.Dev) != historyUUID {
		return CurrentCapacity{}, ErrCurrentUnavailable
	}
	if err := ctx.Err(); err != nil {
		return CurrentCapacity{}, err
	}
	if counters.Bsize <= 0 || counters.Blocks == 0 || counters.Bavail > counters.Blocks || counters.Blocks > math.MaxUint64/uint64(counters.Bsize) {
		return CurrentCapacity{}, ErrCurrentUnavailable
	}
	capacity := counters.Blocks * uint64(counters.Bsize)
	free := counters.Bavail * uint64(counters.Bsize)
	return CurrentCapacity{Capacity: capacity, Used: capacity - free, Free: free}, nil
}
