package apps

import (
	"context"
	"errors"
	"github.com/doguyilmaz/ebb/internal/walk"
	"golang.org/x/sys/unix"
	"io"
	"os"
	"path/filepath"
	"strings"
	"unicode"
	"unicode/utf8"
)

const relatedMetadataMaxBytes = 64 << 10

func relatedPlainPath(path string) bool {
	return filepath.IsAbs(path) && filepath.Clean(path) == path && len(path) <= 4096 &&
		utf8.ValidString(path) && !strings.ContainsFunc(path, unicode.IsControl)
}

// The caller supplies a canonical path. Each directory is opened relative to
// the preceding descriptor, without symlinks. Native provenance refuses cloud
// roots/placeholders before content reads; the opened leaf must match it.
func openRelatedObject(ctx context.Context, path string, directory bool) (*os.File, walk.InspectionLocation, error) {
	var empty walk.InspectionLocation
	if !relatedPlainPath(path) {
		return nil, empty, os.ErrInvalid
	}
	proof, err := walk.ReadInspectionLocation(ctx, path)
	if err != nil {
		return nil, empty, err
	}
	if proof.ResolvedPath() != path {
		return nil, empty, errors.New("linked metadata ancestry is kept")
	}
	fd, err := unix.Open("/", unix.O_RDONLY|unix.O_DIRECTORY|unix.O_CLOEXEC, 0)
	if err != nil {
		return nil, empty, err
	}
	parts := strings.Split(strings.TrimPrefix(path, "/"), "/")
	for i, part := range parts {
		if err := ctx.Err(); err != nil {
			unix.Close(fd)
			return nil, empty, err
		}
		flags := unix.O_RDONLY | unix.O_NOFOLLOW | unix.O_NONBLOCK | unix.O_CLOEXEC
		if i < len(parts)-1 || directory {
			flags |= unix.O_DIRECTORY
		}
		next, err := unix.Openat(fd, part, flags, 0)
		unix.Close(fd)
		if err != nil {
			return nil, empty, err
		}
		fd = next
	}
	f := os.NewFile(uintptr(fd), path)
	info, err := f.Stat()
	if err != nil {
		f.Close()
		return nil, empty, err
	}
	stamp, err := identity(info)
	if err != nil || !proof.MatchesObject(stamp.device, stamp.inode) || bundleDataless(info) ||
		(directory && !info.IsDir()) || (!directory && !info.Mode().IsRegular()) {
		f.Close()
		return nil, empty, errors.New("related metadata object changed or is unavailable")
	}
	if err := proof.Revalidate(ctx); err != nil {
		f.Close()
		return nil, empty, err
	}
	return f, proof, nil
}

func readRelatedMetadata(ctx context.Context, path string, remaining *int64) ([]byte, walk.InspectionLocation, error) {
	return readRelatedMetadataOnDevice(ctx, path, remaining, nil)
}

func readRelatedMetadataOnDevice(ctx context.Context, path string, remaining *int64, device *uint64) ([]byte, walk.InspectionLocation, error) {
	f, proof, err := openRelatedObject(ctx, path, false)
	if err != nil {
		return nil, proof, err
	}
	defer f.Close()
	if device != nil && proof.Device() != *device {
		return nil, proof, errors.New("related metadata is on a different volume")
	}
	before, err := f.Stat()
	if err != nil {
		return nil, proof, err
	}
	stamp, err := identity(before)
	if err != nil || stamp.links != 1 || stamp.size > relatedMetadataMaxBytes || stamp.size < 0 {
		return nil, proof, errors.New("related metadata must be a single-link regular file no larger than 64 KiB")
	}
	if stamp.size > *remaining {
		return nil, proof, errRelatedBudget
	}
	*remaining -= stamp.size
	data, err := io.ReadAll(io.LimitReader(f, stamp.size+1))
	if err != nil {
		return nil, proof, err
	}
	after, err := f.Stat()
	if err != nil {
		return nil, proof, err
	}
	current, err := identity(after)
	if err != nil || current != stamp || int64(len(data)) != stamp.size {
		return nil, proof, errors.New("related metadata changed during its read")
	}
	if err := proof.Revalidate(ctx); err != nil {
		return nil, proof, err
	}
	return data, proof, nil
}
