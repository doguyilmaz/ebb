package walk

import (
	"context"
	"errors"
	"syscall"
)

var ErrScanRootChanged = errors.New("the selected scan location changed or is no longer available; choose it again")
var ErrScanRootBindingUnsupported = errors.New("this reader cannot bind a scan to the selected location")

// CaptureScanRootIdentity observes the actual directory and volume identity.
// This is a read constraint, never provenance or permission for removal.
func CaptureScanRootIdentity(ctx context.Context, path string) (string, error) {
	if err := ctx.Err(); err != nil {
		return "", err
	}
	if !validStoragePath(path) {
		return "", ErrScanRootChanged
	}
	value, err := captureScanRootIdentity(path)
	if ctx.Err() != nil {
		return "", ctx.Err()
	}
	return value, err
}

type boundScanRoot struct {
	fd       int
	identity string
	device   uint64
}

func (r *boundScanRoot) close() { syscall.Close(r.fd) }

func (r *boundScanRoot) validate(ctx context.Context, path string) error {
	current, err := CaptureScanRootIdentity(ctx, path)
	if ctx.Err() != nil {
		return ctx.Err()
	}
	if err != nil || current != r.identity {
		return ErrScanRootChanged
	}
	return nil
}
