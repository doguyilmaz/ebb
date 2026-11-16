package apps

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"unicode"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/walk"
	"golang.org/x/sys/unix"
)

const nativeHostMaxBytes = 64 << 10

func nativeHostPlainPath(path string) bool {
	return filepath.IsAbs(path) && filepath.Clean(path) == path && len(path) <= 4096 &&
		utf8.ValidString(path) && !strings.ContainsFunc(path, unicode.IsControl)
}

// Only the program path is retained. Duplicate keys, case aliases, trailing
// documents and non-stdio records cannot become app-removal evidence.
func nativeHostProgram(data []byte) (string, error) {
	invalid := errors.New("browser registration is not an unambiguous native-host document")
	if len(data) > nativeHostMaxBytes || !utf8.Valid(data) {
		return "", invalid
	}
	d := json.NewDecoder(bytes.NewReader(data))
	start, err := d.Token()
	if err != nil || start != json.Delim('{') {
		return "", invalid
	}
	seen := map[string]bool{}
	var program, kind string
	for d.More() {
		token, err := d.Token()
		key, ok := token.(string)
		if err != nil || !ok || seen[key] {
			return "", invalid
		}
		seen[key] = true
		var value json.RawMessage
		if err := d.Decode(&value); err != nil {
			return "", invalid
		}
		switch key {
		case "path":
			if err := json.Unmarshal(value, &program); err != nil {
				return "", invalid
			}
		case "type":
			if err := json.Unmarshal(value, &kind); err != nil {
				return "", invalid
			}
		default:
			if strings.EqualFold(key, "path") || strings.EqualFold(key, "type") {
				return "", invalid
			}
		}
	}
	if end, err := d.Token(); err != nil || end != json.Delim('}') {
		return "", invalid
	}
	if _, err := d.Token(); !errors.Is(err, io.EOF) {
		return "", invalid
	}
	if kind != "stdio" || !nativeHostPlainPath(program) {
		return "", invalid
	}
	return program, nil
}

// The caller supplies a canonical path. Each directory is opened relative to
// the preceding descriptor, without symlinks. Native provenance refuses cloud
// roots/placeholders before content reads; the opened leaf must match it.
func openNativeHostObject(ctx context.Context, path string, directory bool) (*os.File, walk.InspectionLocation, error) {
	var empty walk.InspectionLocation
	if !nativeHostPlainPath(path) {
		return nil, empty, os.ErrInvalid
	}
	proof, err := walk.ReadInspectionLocation(ctx, path)
	if err != nil {
		return nil, empty, err
	}
	if proof.ResolvedPath() != path {
		return nil, empty, errors.New("linked registration ancestry is kept")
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
		return nil, empty, errors.New("browser registration object changed or is unavailable")
	}
	if err := proof.Revalidate(ctx); err != nil {
		f.Close()
		return nil, empty, err
	}
	return f, proof, nil
}

func readNativeHostManifest(ctx context.Context, path string, remaining *int64) ([]byte, walk.InspectionLocation, error) {
	f, proof, err := openNativeHostObject(ctx, path, false)
	if err != nil {
		return nil, proof, err
	}
	defer f.Close()
	before, err := f.Stat()
	if err != nil {
		return nil, proof, err
	}
	stamp, err := identity(before)
	if err != nil || stamp.links != 1 || stamp.size > nativeHostMaxBytes || stamp.size < 0 {
		return nil, proof, errors.New("registration must be a single-link regular file no larger than 64 KiB")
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
		return nil, proof, errors.New("browser registration changed during its read")
	}
	if err := proof.Revalidate(ctx); err != nil {
		return nil, proof, err
	}
	return data, proof, nil
}
