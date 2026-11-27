package walk

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"syscall"
)

var ErrScanRootChanged = errors.New("the selected scan location changed or is no longer available; choose it again")
var ErrScanRootBindingUnsupported = errors.New("this reader cannot bind a scan to the selected location")
var ErrScanRootDataless = errors.New("the selected folder is online only")
var ErrScanRootNoVolumeID = errors.New("the selected volume did not provide a verifiable identity")
var ErrBoundUpdateNeedsFull = errors.New("a changed folder needs a full scan")

// CaptureScanRootIdentity observes the actual directory and volume identity.
// This is a read constraint, never provenance or permission for removal.
func CaptureScanRootIdentity(ctx context.Context, path string) (string, error) {
	value, err := captureRoot(ctx, path, nil)
	return value.Identity, err
}

type MountedScanRoot struct {
	Identity string
	FS       string
	Capacity uint64
	Free     uint64
	ReadOnly bool
}

// ObserveMountedScanRoot checks the mountpoint and reads both the display
// metadata and scan identity from the opened filesystem. A kernel mount ID
// can be recycled, so the resulting row never combines facts from two mounts.
func ObserveMountedScanRoot(ctx context.Context, path string, mountID [2]int32) (MountedScanRoot, error) {
	return captureRoot(ctx, path, &mountID)
}

func captureRoot(ctx context.Context, path string, mountID *[2]int32) (MountedScanRoot, error) {
	if err := ctx.Err(); err != nil {
		return MountedScanRoot{}, err
	}
	if !validStoragePath(path) {
		return MountedScanRoot{}, ErrScanRootChanged
	}
	value, err := captureScanRoot(path, mountID)
	if ctx.Err() != nil {
		return MountedScanRoot{}, ctx.Err()
	}
	return value, err
}

type boundScanRoot struct {
	fd       int
	identity string
	device   uint64
}

func (r *boundScanRoot) close() { syscall.Close(r.fd) }

// WithBoundFileReads opens regular files beneath the verified scan directory.
// The reader is available until read returns. A changed root retires the result.
func WithBoundFileReads(ctx context.Context, path, expected string, read func(func(string) (*os.File, error)) error) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	root, err := openBoundScanRoot(path, expected)
	if err != nil {
		return err
	}
	defer root.close()
	err = read(func(relative string) (*os.File, error) {
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		if !filepath.IsLocal(relative) || filepath.Clean(relative) != relative || relative == "." {
			return nil, os.ErrInvalid
		}
		return root.openFile(relative)
	})
	if bindingErr := root.validate(ctx, path); bindingErr != nil {
		return bindingErr
	}
	return err
}

func (s *Session) bind(root *boundScanRoot) {
	s.boundRoot = root
	s.ctx, s.boundCancel = context.WithCancel(s.requestContext)
}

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
