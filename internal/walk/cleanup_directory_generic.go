//go:build !darwin

package walk

import "context"

func CheckCleanupDirectory(ctx context.Context, _ string, _, _ uint64) error {
	return ctx.Err()
}
