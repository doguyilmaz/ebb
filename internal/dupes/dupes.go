// Package dupes finds files with the same content among those the last scan
// stored (1 MiB and up), in the person's own folders. Hashing reads files, so
// it runs only when asked: same size first, then the first and last 64 KiB,
// then all of it.
package dupes

import (
	"cmp"
	"context"
	"errors"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
)

type Copy struct {
	Path  string `json:"path"`
	Mtime int64  `json:"mtime"`
	// Bytes is what removing this copy frees (less when part of it is shared).
	Bytes uint64     `json:"bytes"`
	Stamp *FileStamp `json:"stamp,omitempty"`
}

type Group struct {
	Size   uint64 `json:"size"` // of one copy
	Copies []Copy `json:"copies"`
	// Wasted is what removing every copy but the first would free.
	Wasted uint64 `json:"wasted"`
	Hash   string `json:"hash,omitempty"`
}

type Result struct {
	Root          string        `json:"root"`
	ReferencePath string        `json:"referencePath,omitempty"`
	Time          time.Time     `json:"time"`
	MinSize       uint64        `json:"minSize,omitempty"` // actual search threshold; absent in older saved results
	Groups        []Group       `json:"groups"`
	Wasted        uint64        `json:"wasted"`
	Hashed        int           `json:"hashed"`            // files read
	Skipped       int           `json:"skipped,omitempty"` // candidates whose content could not be checked
	Elapsed       time.Duration `json:"elapsed"`
	Verification  string        `json:"verification,omitempty"`
}

type Progress struct {
	Phase string `json:"phase"` // sample | hash
	Done  int    `json:"done"`
	Total int    `json:"total"`
}

// Folders whose files belong to something else are skipped: bundles and
// libraries that break when a file inside goes, app data, dependencies and
// every dot-folder (tool data, VCS, the Trash).
var skipNames = []string{"Library", "node_modules"}

var bundleExts = []string{".app", ".bundle", ".framework", ".photoslibrary", ".musiclibrary", ".imovielibrary", ".tvlibrary",
	".fcpbundle", ".logicx", ".band", ".xcarchive", ".lrlibrary", ".lrdata", ".aplibrary", ".pkg", ".plugin", ".kext", ".xcodeproj",
	".sparsebundle", ".pvm", ".vmwarevm", ".utm", ".key", ".pages", ".numbers", ".rtfd", ".dsym", ".docset", ".xcworkspace",
	".playground", ".xcassets", ".xcdatamodeld", ".scptd", ".appex", ".prefpane", ".qlgenerator", ".mdimporter", ".saver"}

func skipped(name string) bool {
	return strings.HasPrefix(name, ".") || slices.ContainsFunc(skipNames, func(excluded string) bool { return strings.EqualFold(name, excluded) }) || slices.Contains(bundleExts, strings.ToLower(filepath.Ext(name)))
}

const sample = 64 << 10

const StableFilesVerification = "stable-files-v1"

var ErrReferenceUnavailable = errors.New("the selected file is unavailable, excluded, or changed; refresh the scan and choose it again")

type cand struct {
	id    tree.ID
	path  string
	size  uint64
	mtime int64
	bytes uint64
	stamp *FileStamp
	hash  string
}

// Find looks below root (a folder in the tree) for files at least minSize
// big that share their content. Hardlinks and pure clones share their data
// already and are left out.
func Find(ctx context.Context, t *tree.Tree, links volume.Firmlinks, root tree.ID, minSize uint64, progress func(Progress)) (Result, error) {
	return find(ctx, t, links, root, minSize, tree.None, progress)
}

// FindReference restricts content work to the selected file's size and returns
// only its exact-content group. The selected file is the default copy to keep.
// It must be an eligible file below root, already present in this scan.
func FindReference(ctx context.Context, t *tree.Tree, links volume.Firmlinks, root, reference tree.ID, progress func(Progress)) (Result, error) {
	if t.Node(root).Kind != tree.KindDir || reference == tree.None || t.Node(reference).Kind != tree.KindFile {
		return Result{}, ErrReferenceUnavailable
	}
	return find(ctx, t, links, root, 1<<20, reference, progress)
}

func find(ctx context.Context, t *tree.Tree, links volume.Firmlinks, root tree.ID, minSize uint64, reference tree.ID, progress func(Progress)) (Result, error) {
	return findWithReader(ctx, t, links, root, minSize, reference, progress, digestCandidate)
}

func findWithReader(ctx context.Context, t *tree.Tree, links volume.Firmlinks, root tree.ID, minSize uint64, reference tree.ID, progress func(Progress), read func(context.Context, *cand, bool) (string, error)) (Result, error) {
	start := time.Now()
	if err := ctx.Err(); err != nil {
		return Result{}, err
	}
	if err := ValidateScope(t, root); err != nil {
		return Result{}, err
	}
	if progress == nil {
		progress = func(Progress) {}
	}
	// The walk holds the tree's read lock: folders first, their files after.
	var dirs []tree.ID
	t.WalkDirs(root, func(n tree.Node) bool {
		if n.ID != root && skipped(n.Name) {
			return false
		}
		dirs = append(dirs, n.ID)
		return true
	})
	bySize := map[uint64][]cand{}
	var selected *cand
	var referenceSize uint64
	if reference != tree.None {
		referenceSize = t.Node(reference).Logical
	}
	for _, d := range dirs {
		if err := ctx.Err(); err != nil {
			return Result{}, err
		}
		for _, c := range t.Children(d) {
			f := t.Node(c)
			if f.Kind != tree.KindFile || f.Logical < minSize || f.Flags&tree.FlagShared != 0 || f.Flags&tree.FlagClone != 0 && f.Unique == 0 || reference != tree.None && f.Logical != referenceSize {
				continue
			}
			bySize[f.Logical] = append(bySize[f.Logical], cand{id: c, size: f.Logical, mtime: f.MaxMtime})
			if c == reference {
				selected = &cand{id: c, path: t.Path(c), size: f.Logical, mtime: f.MaxMtime}
			}
		}
	}
	if reference != tree.None {
		if selected == nil {
			return Result{}, ErrReferenceUnavailable
		}
		if _, err := read(ctx, selected, true); err != nil {
			if ctx.Err() != nil {
				return Result{}, ctx.Err()
			}
			return Result{}, ErrReferenceUnavailable
		}
	}
	var sized [][]cand
	total := 0
	for _, cs := range bySize {
		if len(cs) > 1 {
			for i := range cs {
				cs[i].path = t.Path(cs[i].id)
				cs[i].bytes = t.Reclaimable(cs[i].id)
			}
			sized = append(sized, cs)
			total += len(cs)
		}
	}
	res := Result{Root: links.Display(t.Path(root)), Time: start, MinSize: minSize}
	var skipped atomic.Int64
	check := func(c *cand, sampled bool) (string, error) {
		hash, err := read(ctx, c, sampled)
		if err != nil {
			skipped.Add(1)
		}
		return hash, err
	}
	if selected != nil {
		res.ReferencePath = links.Display(selected.path)
	}
	sampled, err := regroup(ctx, sized, total, "sample", progress, func(c *cand) (string, error) {
		if selected != nil && c.id == reference {
			c.stamp, c.hash, c.mtime = selected.stamp, selected.hash, selected.mtime
			return c.hash, nil
		}
		return check(c, true)
	})
	if err != nil {
		return res, err
	}
	if selected != nil {
		sampled = slices.DeleteFunc(sampled, func(group []cand) bool {
			return !slices.ContainsFunc(group, func(c cand) bool { return c.id == reference })
		})
	}
	total = 0
	for _, g := range sampled {
		total += len(g)
	}
	referenceChecked := len(sampled) == 0
	full, err := regroup(ctx, sampled, total, "hash", progress, func(c *cand) (string, error) {
		// A file of at most two samples was read whole already.
		if c.size <= 2*sample {
			if c.stamp == nil {
				skipped.Add(1)
				return "", errChanged
			}
			if err := c.stamp.Check(c.path); err != nil {
				skipped.Add(1)
				return "", err
			}
			return c.hash, nil
		}
		hash, err := check(c, false)
		// Exactly one candidate has this ID; regroup joins all workers before
		// referenceChecked is read below.
		if selected != nil && c.id == reference && err == nil {
			referenceChecked = true
		}
		return hash, err
	})
	if err != nil {
		return res, err
	}
	if selected != nil {
		if !referenceChecked || selected.stamp.Check(selected.path) != nil {
			return res, ErrReferenceUnavailable
		}
		full = slices.DeleteFunc(full, func(group []cand) bool {
			return !slices.ContainsFunc(group, func(c cand) bool { return c.id == reference })
		})
	}
	res.Hashed = total
	res.Skipped = int(skipped.Load())
	for _, g := range full {
		// The copy to keep comes first: the one whose removal frees least (it
		// shares its data elsewhere), then the newest.
		slices.SortFunc(g, func(a, b cand) int {
			if a.id == b.id {
				return 0
			}
			if selected != nil && a.id == reference {
				return -1
			}
			if selected != nil && b.id == reference {
				return 1
			}
			return cmp.Or(cmp.Compare(a.bytes, b.bytes), cmp.Compare(b.mtime, a.mtime), cmp.Compare(a.path, b.path))
		})
		grp := Group{Size: g[0].size, Hash: g[0].hash}
		for i, c := range g {
			grp.Copies = append(grp.Copies, Copy{Path: links.Display(c.path), Mtime: c.mtime, Bytes: c.bytes, Stamp: c.stamp})
			if i > 0 {
				grp.Wasted += c.bytes
			}
		}
		res.Groups = append(res.Groups, grp)
		res.Wasted += grp.Wasted
	}
	slices.SortFunc(res.Groups, func(a, b Group) int {
		return cmp.Or(cmp.Compare(b.Wasted, a.Wasted), cmp.Compare(a.Copies[0].Path, b.Copies[0].Path))
	})
	res.Elapsed = time.Since(start)
	res.Verification = StableFilesVerification
	for _, g := range res.Groups {
		for _, c := range g.Copies {
			if c.Stamp == nil || !c.Stamp.Verifiable() {
				res.Verification = ""
			}
		}
	}
	return res, nil
}

// regroup splits each group by key, keeping groups of two or more; files
// that cannot be read drop out.
func regroup(ctx context.Context, groups [][]cand, total int, phase string, progress func(Progress), key func(*cand) (string, error)) ([][]cand, error) {
	type job struct {
		g, i int
	}
	keys := make([][]string, len(groups))
	jobs := make(chan job)
	var mu sync.Mutex
	done := 0
	var wg sync.WaitGroup
	for range 4 {
		wg.Go(func() {
			for j := range jobs {
				k, err := key(&groups[j.g][j.i])
				if err != nil {
					k = ""
				}
				mu.Lock()
				keys[j.g][j.i] = k
				done++
				if done%64 == 0 || done == total {
					progress(Progress{Phase: phase, Done: done, Total: total})
				}
				mu.Unlock()
			}
		})
	}
	var err error
feed:
	for g := range groups {
		keys[g] = make([]string, len(groups[g]))
		for i := range groups[g] {
			select {
			case jobs <- job{g, i}:
			case <-ctx.Done():
				err = ctx.Err()
				break feed
			}
		}
	}
	close(jobs)
	wg.Wait()
	if err != nil {
		return nil, err
	}
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	var out [][]cand
	for g, cs := range groups {
		by := map[string][]cand{}
		for i, c := range cs {
			if k := keys[g][i]; k != "" {
				by[k] = append(by[k], c)
			}
		}
		for _, sub := range by {
			if len(sub) > 1 {
				out = append(out, sub)
			}
		}
	}
	return out, nil
}
