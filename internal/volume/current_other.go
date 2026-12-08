//go:build !darwin

package volume

import "context"

func ReadCurrent(ctx context.Context, root, historyUUID string) (CurrentCapacity, error) {
	return CurrentCapacity{}, ErrCurrentUnavailable
}
