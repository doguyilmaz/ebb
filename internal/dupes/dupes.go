// Package dupes finds files with the same content among those the last scan
// stored (1 MiB and up), in the person's own folders. Hashing reads files, so
// it runs only when asked: same size first, then the first and last 64 KiB,
// then all of it.
package dupes

import (
	"cmp"
	"context"
	"errors"
	"math"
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
	Phase      string `json:"phase"` // sample | hash
	Done       int    `json:"done"`
	Total      int    `json:"total"`
	ReadBytes  uint64 `json:"readBytes,omitempty"`
	TotalBytes uint64 `json:"totalBytes,omitempty"`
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

type sizeCandidate struct {
	id    tree.ID
	group uint32 // One-based index in sized; each group needs at least two tree IDs.
	mtime int64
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

func findWithReader(ctx context.Context, t *tree.Tree, links volume.Firmlinks, root tree.ID, minSize uint64, reference tree.ID, progress func(Progress), read func(context.Context, *cand, bool, *digestBuffer) (string, error)) (Result, error) {
	start := time.Now()
	if err := ctx.Err(); err != nil {
		return Result{}, err
	}
	if err := ValidateScope(t, root); err != nil {
		return Result{}, err
	}
	bySize := map[uint64]sizeCandidate{}
	var sized [][]cand
	var selected *cand
	var referenceSize uint64
	if reference != tree.None {
		referenceSize = t.Node(reference).Logical
	}
	err := t.WalkFiles(ctx, root, func(name string) bool { return !skipped(name) }, func(file tree.FileEntry) {
		if file.Logical < minSize || file.Flags&tree.FlagShared != 0 || file.Flags&tree.FlagClone != 0 && file.Unique == 0 ||
			reference != tree.None && file.Logical != referenceSize {
			return
		}
		candidate := cand{id: file.ID, size: file.Logical, mtime: file.Mtime}
		if file.ID == reference {
			selected = new(cand)
			*selected = candidate
		}
		first, exists := bySize[file.Logical]
		if !exists {
			bySize[file.Logical] = sizeCandidate{id: file.ID, mtime: file.Mtime}
			return
		}
		if first.group == 0 {
			sized = append(sized, []cand{{id: first.id, size: file.Logical, mtime: first.mtime}, candidate})
			bySize[file.Logical] = sizeCandidate{group: uint32(len(sized))}
			return
		}
		group := first.group - 1
		sized[group] = append(sized[group], candidate)
	})
	if err != nil {
		return Result{}, err
	}
	if reference != tree.None {
		if selected == nil {
			return Result{}, ErrReferenceUnavailable
		}
		selected.path = t.Path(reference)
		var buffer digestBuffer
		if _, err := read(ctx, selected, true, &buffer); err != nil {
			if ctx.Err() != nil {
				return Result{}, ctx.Err()
			}
			return Result{}, ErrReferenceUnavailable
		}
	}
	total := 0
	for _, cs := range sized {
		for i := range cs {
			if err := ctx.Err(); err != nil {
				return Result{}, err
			}
			cs[i].path = t.Path(cs[i].id)
			cs[i].bytes = t.Reclaimable(cs[i].id)
		}
		total += len(cs)
	}
	res := Result{Root: links.Display(t.Path(root)), Time: start, MinSize: minSize}
	var skipped atomic.Int64
	check := func(c *cand, sampled bool, buffer *digestBuffer) (string, error) {
		hash, err := read(ctx, c, sampled, buffer)
		if err != nil {
			skipped.Add(1)
		}
		return hash, err
	}
	if selected != nil {
		res.ReferencePath = links.Display(selected.path)
	}
	sampled, err := regroup(ctx, sized, Progress{Phase: "sample", Total: total}, progress, func(c *cand, buffer *digestBuffer) (string, error) {
		if selected != nil && c.id == reference {
			c.stamp, c.hash, c.mtime = selected.stamp, selected.hash, selected.mtime
			return c.hash, nil
		}
		return check(c, true, buffer)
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
	var totalBytes uint64
	for _, g := range sampled {
		total += len(g)
		// Small files were already read whole during sampling. Fall back
		// to file counts if the combined stream size cannot be represented.
		size := g[0].size
		if size > 2*sample {
			if size > (math.MaxUint64-totalBytes)/uint64(len(g)) {
				totalBytes = math.MaxUint64
			} else {
				totalBytes += size * uint64(len(g))
			}
		}
	}
	if totalBytes == math.MaxUint64 {
		totalBytes = 0
	}
	referenceChecked := len(sampled) == 0
	full, err := regroup(ctx, sampled, Progress{Phase: "hash", Total: total, TotalBytes: totalBytes}, progress, func(c *cand, buffer *digestBuffer) (string, error) {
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
			if c.id == reference {
				referenceChecked = true
			}
			return c.hash, nil
		}
		hash, err := check(c, false, buffer)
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
func regroup(ctx context.Context, groups [][]cand, status Progress, progress func(Progress), key func(*cand, *digestBuffer) (string, error)) ([][]cand, error) {
	if status.Total == 0 || ctx.Err() != nil {
		return nil, ctx.Err()
	}
	if progress != nil {
		progress(status)
		if err := ctx.Err(); err != nil {
			return nil, err
		}
	}
	type job struct {
		g, i int
	}
	keys := make([][]string, len(groups))
	jobs := make(chan job)
	var mu sync.Mutex
	last := time.Now()
	publish := func() {
		if ctx.Err() == nil && (status.Done == status.Total || time.Since(last) >= 250*time.Millisecond) {
			progress(status)
			last = time.Now()
		}
	}
	var onRead func(int)
	if progress != nil && status.TotalBytes > 0 {
		onRead = func(n int) {
			mu.Lock()
			status.ReadBytes += uint64(n)
			publish()
			mu.Unlock()
		}
	}
	var wg sync.WaitGroup
	for range min(4, status.Total) {
		wg.Go(func() {
			buffer := digestBuffer{onRead: onRead}
			for j := range jobs {
				if ctx.Err() != nil {
					return
				}
				k, err := key(&groups[j.g][j.i], &buffer)
				if err != nil {
					k = ""
				}
				keys[j.g][j.i] = k
				if progress != nil {
					mu.Lock()
					status.Done++
					publish()
					mu.Unlock()
				}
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
			if err := ctx.Err(); err != nil {
				return nil, err
			}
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
