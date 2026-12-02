package apps

import (
	"cmp"
	"context"
	"crypto/sha256"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"unicode"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/plist"
)

// Bundle has live identity/version metadata, deliberately without invented
// zero size or related-file ownership. The private stamp never comes from UI.
type Bundle struct {
	Name                  string `json:"name"`
	BundleID              string `json:"bundleId"`
	Version               string `json:"version,omitempty"`
	Path                  string `json:"path"`
	Executable            string `json:"executable,omitempty"`
	Apple                 bool   `json:"apple"`
	SystemProtected       bool   `json:"systemProtected"`
	RootOwned             bool   `json:"rootOwned"`
	RequiresAuthorization bool   `json:"requiresAuthorization"`
	// UI cache hint for this metadata observation, never a planning proof or
	// executable/resource integrity assessment. Older clients may ignore it.
	MetadataRevision string `json:"metadataRevision,omitempty"`
	stamp            bundleStamp
}

type bundleStamp struct {
	resolved      string
	directory     fileIdentity
	infoPath      string
	infoDirectory fileIdentity
	info          fileIdentity
	digest        [32]byte
}

type fileIdentity struct {
	device            uint64
	inode             uint64
	size              int64
	modified, changed int64
	mode              os.FileMode
	owner, group      uint32
	links             uint64
}

func identity(info os.FileInfo) (fileIdentity, error) {
	st, ok := info.Sys().(*syscall.Stat_t)
	if !ok {
		return fileIdentity{}, errors.New("filesystem identity is unavailable")
	}
	return fileIdentity{uint64(st.Dev), st.Ino, info.Size(), info.ModTime().UnixNano(), bundleChangeTime(st), info.Mode(), st.Uid, st.Gid, uint64(st.Nlink)}, nil
}

func ReadBundle(ctx context.Context, path string) (Bundle, error) {
	return readBundle(ctx, path, nil)
}

func readBundle(ctx context.Context, path string, reserve func(int64) bool) (Bundle, error) {
	return readBundleMetadata(ctx, path, reserve, false)
}

// Process identity supports flat iOS/Simulator bundles, without publishing a
// partial Bundle as an installed/removal candidate or checking trashability.
func readProcessBundleIdentifier(ctx context.Context, path string, reserve func(int64) bool) (string, error) {
	bundle, err := readBundleMetadata(ctx, path, reserve, true)
	return bundle.BundleID, err
}

func readBundleMetadata(ctx context.Context, path string, reserve func(int64) bool, processIdentityOnly bool) (Bundle, error) {
	if err := ctx.Err(); err != nil {
		return Bundle{}, err
	}
	if !filepath.IsAbs(path) || filepath.Clean(path) != path || !utf8.ValidString(path) || len(path) > 4096 || !strings.EqualFold(filepath.Ext(path), ".app") {
		return Bundle{}, errors.New("choose a plain absolute application bundle path")
	}
	before, err := os.Lstat(path)
	if err != nil {
		return Bundle{}, err
	}
	if !before.IsDir() || before.Mode()&os.ModeSymlink != 0 {
		return Bundle{}, errors.New("application bundle must be a directory, not a symbolic link")
	}
	if bundleDataless(before) {
		return Bundle{}, errors.New("download this application in Finder before reviewing it")
	}
	resolved, err := filepath.EvalSymlinks(path)
	if err != nil {
		return Bundle{}, err
	}
	root, err := os.OpenRoot(path)
	if err != nil {
		return Bundle{}, err
	}
	defer root.Close()
	opened, err := root.Stat(".")
	if err != nil || !os.SameFile(before, opened) {
		return Bundle{}, errors.New("application changed while opening it")
	}
	directory, err := identity(opened)
	if err != nil {
		return Bundle{}, err
	}
	var data []byte
	var infoID fileIdentity
	var infoPath string
	var metadataDirectory fileIdentity
	locations := []string{"Contents", "WrappedBundle"}
	if processIdentityOnly {
		locations = append(locations, ".")
	}
	for _, location := range locations {
		// Some iOS-on-Mac bundles use an internal WrappedBundle link. Root
		// confines it to the selected application instead of following outside.
		dir, err := root.Stat(location)
		if errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil || !dir.IsDir() || bundleDataless(dir) {
			return Bundle{}, errors.New("application metadata directory is unreadable, outside the bundle or not downloaded")
		}
		dirID, err := identity(dir)
		if err != nil {
			return Bundle{}, err
		}
		metadata, err := root.OpenRoot(location)
		if err != nil {
			return Bundle{}, err
		}
		defer metadata.Close()
		openedDir, err := metadata.Stat(".")
		if err != nil || !os.SameFile(dir, openedDir) || bundleDataless(openedDir) {
			return Bundle{}, errors.New("application metadata directory changed while opening it")
		}
		observed, err := metadata.Lstat("Info.plist")
		if errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil || !observed.Mode().IsRegular() || observed.Size() > 1<<20 || bundleDataless(observed) {
			return Bundle{}, errors.New("application Info.plist must be a downloaded regular file no larger than 1 MiB")
		}
		file, err := metadata.OpenFile("Info.plist", os.O_RDONLY|syscall.O_NONBLOCK|syscall.O_NOFOLLOW, 0)
		if err != nil {
			return Bundle{}, err
		}
		data, infoID, err = readBundlePlist(file, observed, reserve)
		file.Close()
		if err != nil {
			return Bundle{}, err
		}
		current, err := metadata.Lstat("Info.plist")
		if err != nil {
			return Bundle{}, err
		}
		currentID, err := identity(current)
		if err != nil || currentID != infoID {
			return Bundle{}, errors.New("application metadata changed while reading it")
		}
		currentDir, err := root.Stat(location)
		if err != nil {
			return Bundle{}, err
		}
		currentDirID, err := identity(currentDir)
		if err != nil || currentDirID != dirID {
			return Bundle{}, errors.New("application metadata directory changed during its read")
		}
		metadataDirectory = dirID
		infoPath = filepath.Join(location, "Info.plist")
		break
	}
	if infoPath == "" {
		return Bundle{}, errors.New("application has no supported Info.plist")
	}
	keys := []string{"CFBundleIdentifier"}
	if !processIdentityOnly {
		keys = append(keys, "CFBundleName", "CFBundleDisplayName", "CFBundleShortVersionString", "CFBundleExecutable")
	}
	values, err := plist.StringsData(ctx, data, keys...)
	if err != nil {
		return Bundle{}, err
	}
	id := values["CFBundleIdentifier"]
	if !validBundleIdentifier(id) {
		return Bundle{}, errors.New("application identifier is missing or invalid")
	}
	name := cmp.Or(values["CFBundleDisplayName"], values["CFBundleName"], strings.TrimSuffix(filepath.Base(path), filepath.Ext(path)))
	version, executable := values["CFBundleShortVersionString"], values["CFBundleExecutable"]
	if len(name) > 4096 || len(version) > 4096 || len(executable) > 255 || strings.ContainsAny(executable, "/\\\x00") || executable == "." || executable == ".." {
		return Bundle{}, errors.New("application display metadata exceeds its limits")
	}
	after, err := os.Lstat(path)
	if err != nil {
		return Bundle{}, err
	}
	afterID, err := identity(after)
	if err != nil || afterID != directory {
		return Bundle{}, errors.New("application changed while reading its metadata")
	}
	if current, err := filepath.EvalSymlinks(path); err != nil || current != resolved {
		return Bundle{}, errors.New("application alias changed while reading it")
	}
	authorization := false
	if !processIdentityOnly {
		authorization = !CanTrashBundle(path)
	}
	if err := ctx.Err(); err != nil {
		return Bundle{}, err
	}
	stamp := bundleStamp{resolved: resolved, directory: directory, infoPath: infoPath, infoDirectory: metadataDirectory, info: infoID, digest: sha256.Sum256(data)}
	return Bundle{Name: name, BundleID: id, Version: version, Path: path, Executable: executable, Apple: strings.HasPrefix(strings.ToLower(id), "com.apple."), SystemProtected: systemProtectedBundle(path, resolved, opened), RootOwned: directory.owner == 0, RequiresAuthorization: authorization, MetadataRevision: metadataRevision(stamp), stamp: stamp}, nil
}

func validBundleIdentifier(id string) bool {
	return len(id) > 0 && len(id) <= 255 && !strings.ContainsAny(id, "/\\\x00") &&
		!strings.ContainsFunc(id, func(r rune) bool { return unicode.IsControl(r) || unicode.IsSpace(r) }) && id != "." && id != ".."
}

func readBundlePlist(file *os.File, observed os.FileInfo, reserve func(int64) bool) ([]byte, fileIdentity, error) {
	before, err := file.Stat()
	if err != nil || !before.Mode().IsRegular() || !os.SameFile(observed, before) || before.Size() < 0 || before.Size() > 1<<20 {
		return nil, fileIdentity{}, errors.New("application metadata changed before its read")
	}
	id, err := identity(before)
	if err != nil {
		return nil, fileIdentity{}, err
	}
	observedID, err := identity(observed)
	if err != nil || observedID != id {
		return nil, fileIdentity{}, errors.New("application metadata changed before its read")
	}
	if reserve != nil && !reserve(before.Size()) {
		return nil, fileIdentity{}, errors.New("application catalogue reached its metadata read budget")
	}
	data := make([]byte, before.Size()+1)
	n, err := file.ReadAt(data, 0)
	if err != nil && !errors.Is(err, io.EOF) {
		return nil, fileIdentity{}, err
	}
	after, err := file.Stat()
	if err != nil {
		return nil, fileIdentity{}, err
	}
	updated, err := identity(after)
	if err != nil || updated != id || int64(n) != before.Size() {
		return nil, fileIdentity{}, errors.New("application metadata changed during its read")
	}
	return data[:n], id, nil
}

func (b Bundle) Revalidate(ctx context.Context) error {
	if b.stamp == (bundleStamp{}) {
		return errors.New("application identity did not come from an owned metadata read")
	}
	current, err := ReadBundle(ctx, b.Path)
	if err != nil {
		return fmt.Errorf("read application again: %w", err)
	}
	if current != b {
		return errors.New("application changed: review it again")
	}
	return nil
}
