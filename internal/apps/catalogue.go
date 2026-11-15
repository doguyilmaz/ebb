package apps

import (
	"cmp"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"io"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/sys"
)

type CatalogueSource struct {
	Directories       []string
	AdditionalBundles []string
}

type Catalogue struct {
	Bundles     []Bundle         `json:"apps"`
	Locations   []string         `json:"locations"`
	Complete    bool             `json:"complete"` // only the requested locations, never an exhaustive whole-Mac claim
	Issues      []CatalogueIssue `json:"issues,omitempty"`
	Revision    string           `json:"revision,omitempty"` // observation hint, never planning authority
	source      CatalogueSource
	valid       bool
	fingerprint [32]byte
	directories []catalogueDirectory
	nonBundles  map[[32]byte]bool
}

type CatalogueIssue struct {
	Path    string `json:"path"`
	Message string `json:"message"`
}

func DefaultCatalogueSource(env sys.Env) CatalogueSource {
	home := env.Home()
	roots := []string{filepath.Join(home, "Applications"), filepath.Join(home, "Desktop"), filepath.Join(home, "Downloads")}
	if !sys.Sandboxed(env) {
		roots = append([]string{"/Applications", "/System/Applications"}, roots...)
	}
	return CatalogueSource{Directories: roots}
}

func (source CatalogueSource) Read(ctx context.Context) (Catalogue, error) {
	if len(source.Directories) > 64 || len(source.AdditionalBundles) > 64 {
		return Catalogue{}, errors.New("too many application catalogue locations")
	}
	inputBytes := 0
	for _, paths := range [][]string{source.Directories, source.AdditionalBundles} {
		for _, path := range paths {
			inputBytes += len(path)
			if len(path) > 4096 || inputBytes > 1<<20 || !utf8.ValidString(path) || strings.ContainsRune(path, 0) {
				return Catalogue{}, errors.New("application catalogue paths exceed their bounds")
			}
		}
	}
	out := Catalogue{Bundles: []Bundle{}, Complete: len(source.Directories) > 0, Locations: slices.Clone(source.Directories), source: CatalogueSource{Directories: slices.Clone(source.Directories), AdditionalBundles: slices.Clone(source.AdditionalBundles)}, valid: true}
	issue := func(path, message string) {
		out.Complete = false
		if len(out.Issues) < 128 {
			out.Issues = append(out.Issues, CatalogueIssue{path, message})
		}
	}
	paths := map[string]bool{}
	var observed []catalogueDirectory
	visited := map[fileIdentity]bool{}
	remaining := 32768
	var readDirectory func(string, bool) error
	readDirectory = func(path string, nested bool) error {
		if err := ctx.Err(); err != nil {
			return err
		}
		if !filepath.IsAbs(path) || filepath.Clean(path) != path {
			issue(path, "Choose a plain absolute catalogue location.")
			return nil
		}
		if strings.EqualFold(filepath.Ext(path), ".app") {
			if len(paths) < 8192 {
				paths[path] = true
			} else {
				issue(path, "The catalogue reached its application limit.")
			}
			return nil
		}
		if len(observed) >= 1024 {
			issue(path, "The catalogue reached its folder limit; choose an app directly if it is missing.")
			return nil
		}
		info, err := os.Stat(path)
		if errors.Is(err, os.ErrNotExist) {
			return nil
		}
		if err != nil || !info.IsDir() || bundleDataless(info) {
			issue(path, "This location could not be read without downloading or following unavailable data.")
			return nil
		}
		id, err := identity(info)
		if err != nil {
			issue(path, "Filesystem identity is unavailable.")
			return nil
		}
		if visited[id] {
			return nil
		}
		visited[id] = true
		file, err := os.Open(path)
		if err != nil {
			issue(path, "This application location could not be opened.")
			return nil
		}
		defer file.Close()
		opened, err := file.Stat()
		if err != nil || !os.SameFile(info, opened) {
			issue(path, "This application location changed while opening it.")
			return nil
		}
		observed = append(observed, catalogueDirectory{path, id})
		for {
			if err := ctx.Err(); err != nil {
				return err
			}
			entries, err := file.ReadDir(128)
			if err != nil && !errors.Is(err, io.EOF) {
				issue(path, "This application location was only partly read.")
				return nil
			}
			for _, entry := range entries {
				remaining--
				if remaining < 0 {
					issue(path, "The catalogue reached its entry limit; choose an app directly if it is missing.")
					return nil
				}
				if !entry.IsDir() || entry.Type()&os.ModeSymlink != 0 {
					// A link, file or unavailable entry with an app-shaped name
					// is not an app disappearance. Retain only a bounded path
					// hash (the shared directory-entry budget also bounds this).
					if strings.EqualFold(filepath.Ext(entry.Name()), ".app") {
						if out.nonBundles == nil {
							out.nonBundles = map[[32]byte]bool{}
						}
						out.nonBundles[sha256.Sum256([]byte(strings.ToLower(filepath.Join(path, entry.Name()))))] = true
					}
					continue
				}
				child := filepath.Join(path, entry.Name())
				if strings.EqualFold(filepath.Ext(entry.Name()), ".app") {
					if len(paths) >= 8192 {
						issue(path, "The catalogue reached its application limit.")
						return nil
					}
					paths[child] = true
				} else if !nested {
					if err := readDirectory(child, true); err != nil {
						return err
					}
				}
			}
			if errors.Is(err, io.EOF) {
				return nil
			}
		}
	}
	for _, path := range source.Directories {
		if remaining < 0 {
			break
		}
		if err := readDirectory(path, false); err != nil {
			return Catalogue{}, err
		}
	}
	for _, path := range source.AdditionalBundles {
		if len(paths) >= 8192 && !paths[path] {
			issue(path, "The catalogue reached its application limit.")
			continue
		}
		paths[path] = true
	}
	ordered := make([]string, 0, len(paths))
	for path := range paths {
		ordered = append(ordered, path)
	}
	slices.Sort(ordered)
	values := make([]Bundle, len(ordered))
	failures := make([]error, len(ordered))
	var next atomic.Uint64
	var readBytes, retainedBytes atomic.Int64
	var exhausted atomic.Bool
	reserve := func(n int64) bool {
		for {
			old := readBytes.Load()
			if n > (64<<20)-old {
				exhausted.Store(true)
				return false
			}
			if readBytes.CompareAndSwap(old, old+n) {
				return true
			}
		}
	}
	var workers sync.WaitGroup
	for range min(4, len(ordered)) {
		workers.Go(func() {
			for {
				index := int(next.Add(1) - 1)
				if index >= len(ordered) || ctx.Err() != nil || exhausted.Load() {
					return
				}
				value, err := readBundle(ctx, ordered[index], reserve)
				if err == nil {
					size := int64(len(value.Name) + len(value.BundleID) + len(value.Version) + len(value.Path) + len(value.Executable) + len(value.stamp.resolved) + len(value.stamp.infoPath))
					if retainedBytes.Add(size) > 4<<20 {
						retainedBytes.Add(-size)
						exhausted.Store(true)
						err = errors.New("application catalogue reached its metadata retention budget")
					}
				}
				if err == nil {
					values[index] = value
				}
				failures[index] = err
			}
		})
	}
	workers.Wait()
	if err := ctx.Err(); err != nil {
		return Catalogue{}, err
	}
	type objectKey struct{ device, inode uint64 }
	seen := map[objectKey]bool{}
	for i, path := range ordered {
		if values[i].Path == "" && failures[i] == nil {
			if out.Complete {
				issue(path, "The catalogue reached its metadata budget; choose a missing app directly.")
			}
			continue
		}
		if failures[i] != nil {
			message := failures[i].Error()
			if len(message) > 512 {
				message = strings.ToValidUTF8(message[:512], "�") + "…"
			}
			issue(path, "This app's identity metadata could not be read: "+message)
			continue
		}
		key := objectKey{values[i].stamp.directory.device, values[i].stamp.directory.inode}
		if !seen[key] {
			seen[key] = true
			out.Bundles = append(out.Bundles, values[i])
		}
	}
	for _, directory := range observed {
		info, err := os.Stat(directory.path)
		if err != nil {
			issue(directory.path, "This application location changed; read it again.")
			continue
		}
		current, err := identity(info)
		if err != nil || current != directory.stamp {
			issue(directory.path, "This application location changed during the read.")
		}
	}
	slices.SortFunc(out.Bundles, func(a, b Bundle) int {
		return cmp.Or(strings.Compare(strings.ToLower(a.Name), strings.ToLower(b.Name)), strings.Compare(a.Path, b.Path))
	})
	out.fingerprint = catalogueFingerprint(out)
	out.Revision = hex.EncodeToString(out.fingerprint[:])
	out.directories = observed
	return out, nil
}

func (catalogue Catalogue) Revalidate(ctx context.Context) error {
	if !catalogue.valid || catalogue.Revision != hex.EncodeToString(catalogue.fingerprint[:]) {
		return errors.New("application catalogue did not come from an owned metadata read")
	}
	current, err := catalogue.source.Read(ctx)
	if err != nil {
		return err
	}
	if catalogue.Complete != current.Complete || catalogueFingerprint(catalogue) != catalogue.fingerprint || current.fingerprint != catalogue.fingerprint {
		return errors.New("application catalogue changed: review it again")
	}
	return nil
}
