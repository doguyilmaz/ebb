// Package walk scans a directory tree in parallel. Workers only read
// directories; one builder goroutine owns every write to the tree, so the
// arena needs no fine-grained locking and readers can watch it fill live.
package walk

import (
	"context"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"

	"github.com/doguyilmaz/ebb/internal/tree"
)

type Options struct {
	Root                 string
	ExpectedRootIdentity string // optional, captured by CaptureScanRootIdentity; native reader required
	Threads              int    // 0 selects the platform reader default
	Gentle               bool   // throttled I/O for background scans
	SmallThreshold       uint64 // 0 → 1 MiB
	Reader               string // "" picks the fastest reader for the platform; "generic" forces ReadDir+Lstat
	maxOpen              int64  // directories kept open at once; 0 derives it from the process limit
	inspectionPolicy     *InspectionPolicy
	inspectionBudget     *inspectionBudget
}

type Progress struct {
	Phase                        string
	Dirs, Files, Bytes, Problems uint64
	Path                         string
	Elapsed                      time.Duration
	Done                         bool
}

type Problem struct {
	Path string `json:"path"`
	Err  string `json:"err"`
}

type Result struct {
	Tree                 *tree.Tree
	Problems             []Problem
	Elapsed              time.Duration
	Dirs, Files          uint64
	HasStorageBoundaries bool // a mount, sync root or undownloaded item was observed
	OnlineOnlyFiles      uint64
	OnlineOnlyFolders    uint64
}

const (
	// Batches from huge directories are dropped instead of pooled so a few
	// outliers do not pin their buffers for the whole scan.
	maxPooledEntries = 4 << 10
	maxPooledNames   = 256 << 10
	maxBlockEntries  = 16 << 10

	efMayShareBlocks = 0x1
	efIsSyncRoot     = 0x4
	sfDataless       = 0x40000000
)

type entry struct {
	nameOff   uint32
	nameLen   uint16
	kind      tree.Kind
	mount     bool
	alloc     uint64
	logical   uint64
	mtime     int64
	nlink     uint32
	children  uint32
	ino       uint64
	flags     uint32
	ext       uint32
	cloneID   uint64
	cloneRefs uint32
	err       syscall.Errno
}

type entryBlock struct {
	entries []entry
	names   []byte
}

type smallFiles struct {
	count          uint64
	markers        uint16
	alloc, logical uint64
	mtime          int64
}

// A descriptor-relative read only needs the last component. Keep the
// parent chain immutable so progress can render it after the descriptor
// closes or the reader reuses its batch.
type scanPath struct {
	parent *scanPath
	name   string
}

func (p *scanPath) full() string {
	if p.parent == nil {
		return p.name
	}
	var parts [24]string
	names := parts[:0]
	n := 0
	for p.parent != nil {
		names = append(names, p.name)
		n += 1 + len(p.name)
		p = p.parent
	}
	root := strings.TrimSuffix(p.name, "/")
	var path strings.Builder
	path.Grow(len(root) + n)
	path.WriteString(root)
	for i := len(names) - 1; i >= 0; i-- {
		path.WriteByte('/')
		path.WriteString(names[i])
	}
	return path.String()
}

type batch struct {
	parentPath     *scanPath
	foldBelow      uint64
	folded         smallFiles
	budget         *inspectionBudget
	dir            tree.ID
	path           string
	entries        []entry
	names          []byte
	fullBlocks     []entryBlock
	err            error
	directoryMtime int64 // refreshed directory itself; synthetic root stays zero
	// fd stays open after reading so subfolders open relative to it; the
	// builder hands it to their jobs.
	fd            *dirFD
	refresh, deep bool
}

// Resolve once when a path is needed for an error or for all child jobs.
func (b *batch) resolvePath() {
	if b.parentPath != nil {
		b.path = (&scanPath{b.parentPath, b.path}).full()
		b.parentPath = nil
	}
}

// dirFD is an open directory shared by the jobs of its subfolders. Opening a
// child with openat skips the kernel's lookup of every path component, which
// was the largest part of a scan.
type dirFD struct {
	location *scanPath
	fd       int
	refs     atomic.Int32
	open     *atomic.Int64
}

func (d *dirFD) release() {
	if d != nil && d.refs.Add(-1) == 0 {
		closeFD(d.fd)
		d.open.Add(-1)
	}
}

func (e *entry) nameIn(names []byte) []byte { return names[e.nameOff : e.nameOff+uint32(e.nameLen)] }

// Entries retain the order in which the directory reader observed them.
func (b *batch) allEntries(yield func(*entry, []byte) bool) {
	visit := func(entries []entry, names []byte) bool {
		for i := range entries {
			e := &entries[i]
			if !yield(e, e.nameIn(names)) {
				return false
			}
		}
		return true
	}
	for _, block := range b.fullBlocks {
		if !visit(block.entries, block.names) {
			return
		}
	}
	visit(b.entries, b.names)
}

func (b *batch) addName(name string) (uint32, uint16) {
	off := uint32(len(b.names))
	b.names = append(b.names, name...)
	return off, uint16(len(name))
}

type reader interface {
	// readDir lists j's directory into b. A reader that can keep the
	// directory open sets b.fd when s still has descriptors to spare.
	readDir(s *Session, j job, b *batch) error
}

type job struct {
	path     string // queued parent path, then full path or name relative to parent.fd
	child    string // subfolder name to append when a reader takes the job
	dir      tree.ID
	children uint32
	parent   *dirFD // open parent directory, or nil to open by path
	// refresh lists a folder already in the tree again; deep also lists
	// everything below it again.
	refresh, deep bool
}

type queue struct {
	mu     sync.Mutex
	cond   *sync.Cond
	jobs   []job
	closed bool
}

func newQueue() *queue {
	q := &queue{}
	q.cond = sync.NewCond(&q.mu)
	return q
}

func (q *queue) push(j job) {
	q.mu.Lock()
	// Keep a wide directory ready for the next reader while its siblings queue.
	// Counts are hints only. Every job is read through EOF.
	if i := len(q.jobs) - 1; i >= 0 && q.jobs[i].children >= 1024 && q.jobs[i].children > j.children {
		q.jobs[i], j = j, q.jobs[i]
	}
	q.jobs = append(q.jobs, j)
	q.mu.Unlock()
	q.cond.Signal()
}

func (q *queue) pop() (job, bool) {
	q.mu.Lock()
	defer q.mu.Unlock()
	for len(q.jobs) == 0 && !q.closed {
		q.cond.Wait()
	}
	if len(q.jobs) == 0 {
		return job{}, false
	}
	end := len(q.jobs) - 1
	j := q.jobs[end]
	// The queue can peak at thousands of jobs after reading one wide folder.
	// Release the popped slot's path and parent while the scan is still running.
	q.jobs[end] = job{}
	q.jobs = q.jobs[:end]
	return j, true
}

// close returns the number of jobs it discarded. Popped jobs still belong to
// their readers, which release those references before reporting completion.
func (q *queue) close() int {
	q.mu.Lock()
	jobs := q.jobs
	q.jobs = nil
	q.closed = true
	q.mu.Unlock()
	q.cond.Broadcast()
	for i := range jobs {
		jobs[i].parent.release()
	}
	return len(jobs)
}

type Session struct {
	ctx            context.Context
	requestContext context.Context
	boundRoot      *boundScanRoot
	boundCancel    context.CancelFunc
	scanErr        error // builder-owned, read only after done closes
	opt            Options
	t              *tree.Tree
	q              *queue
	batches        chan *batch
	largeBatches   chan *batch
	pool           sync.Pool
	threshold      uint64
	start          time.Time

	dirs, files, bytes, nproblems atomic.Uint64
	currentMu                     sync.Mutex
	current                       scanPath

	root, ioRoot    string
	selection       *pathSelection
	removed         bool // a refresh took nodes out; the arena needs compacting
	update          bool // an update sorts only the folders it touched
	storageBoundary bool
	onlineOnlyFiles uint64
	onlineOnlyDirs  uint64
	touched         []tree.ID // successfully listed during this update
	removedParents  []tree.ID // need new totals even if never listed
	openFDs         atomic.Int64
	fdBudget        int64
	pending         int
	initialDirs     uint64 // actual initial jobs, including zero for an unchanged update
	problems        []Problem
	done            chan struct{}
	elapsed         time.Duration
}

// Start validates the root and begins scanning in the background.
func Start(ctx context.Context, opt Options) (*Session, error) {
	return start(ctx, opt, nil)
}

func start(ctx context.Context, opt Options, paths []string) (*Session, error) {
	if err := ctx.Err(); err != nil && opt.ExpectedRootIdentity != "" {
		return nil, err
	}
	root, err := filepath.Abs(opt.Root)
	if err != nil {
		return nil, err
	}
	var bound *boundScanRoot
	if opt.ExpectedRootIdentity != "" {
		if opt.Reader != "" || paths != nil {
			return nil, ErrScanRootBindingUnsupported
		}
		bound, err = openBoundScanRoot(root, opt.ExpectedRootIdentity)
		if err != nil {
			return nil, err
		}
		// Ownership transfers only after all synchronous setup succeeds.
		defer func() {
			if bound != nil {
				bound.close()
			}
		}()
	}
	// Reads go through the resolved root so no path component is a symlink;
	// the tree keeps the name the caller used.
	ioRoot := root
	if bound == nil {
		if err := preventMaterialization(); err != nil {
			return nil, err
		}
		st, err := os.Stat(root)
		if err != nil {
			return nil, err
		}
		if !st.IsDir() {
			return nil, fmt.Errorf("%s is not a directory", root)
		}
		if statFields(st.Sys().(*syscall.Stat_t)).flags&sfDataless != 0 {
			return nil, errors.New("download this folder in Finder before scanning it")
		}
		if resolved, err := filepath.EvalSymlinks(root); err == nil {
			ioRoot = resolved
		}
	}
	selection, err := newPathSelection(root, ioRoot, paths)
	if err != nil {
		return nil, err
	}
	s := newSession(ctx, opt, tree.New(root), root, ioRoot)
	s.selection = selection
	if err := s.recordScanNamespace(); err != nil {
		return nil, err
	}
	if bound != nil {
		s.bind(bound)
		bound = nil
	}
	if selection != nil {
		flags := tree.FlagInspection
		if !selection.complete(ioRoot) {
			flags |= tree.FlagPartial
		}
		s.t.Write(func(w *tree.Writer) { w.SetFlags(s.t.Root(), flags) })
	}
	s.run([]job{{path: ioRoot, dir: s.t.Root()}})
	return s, nil
}

func newSession(ctx context.Context, opt Options, t *tree.Tree, root, ioRoot string) *Session {
	if opt.Threads <= 0 {
		limit := 8
		if runtime.GOOS == "darwin" && runtime.GOARCH == "arm64" && opt.Reader != "generic" {
			// Extra bulk readers contend during directory opens on Apple Silicon.
			limit = 4
		}
		opt.Threads = min(limit, runtime.NumCPU())
	}
	opt.Threads = min(opt.Threads, 64)
	if opt.SmallThreshold == 0 {
		opt.SmallThreshold = 1 << 20
	}
	s := &Session{
		ctx: ctx, requestContext: ctx, opt: opt, t: t, q: newQueue(),
		batches: make(chan *batch, 256), largeBatches: make(chan *batch),
		threshold: opt.SmallThreshold, start: time.Now(), done: make(chan struct{}), root: root, ioRoot: ioRoot,
	}
	s.pool.New = func() any { return &batch{} }
	s.fdBudget = opt.maxOpen
	if s.fdBudget == 0 {
		s.fdBudget = fdBudget()
	}
	return s
}

// run queues the first jobs, then starts the readers and the builder.
func (s *Session) run(jobs []job) {
	r := newReader(s.opt.Reader)
	s.pending = len(jobs)
	s.initialDirs = uint64(len(jobs))
	for _, j := range jobs {
		s.q.push(j)
	}
	if len(jobs) == 0 {
		s.q.close()
	}
	var workers sync.WaitGroup
	for range s.opt.Threads {
		workers.Go(func() { s.work(r) })
	}
	go func() {
		workers.Wait()
		close(s.batches)
	}()
	go s.build()
}

func (s *Session) work(r reader) {
	j, ok := s.q.pop()
	if !ok {
		return
	}
	var foldBelow uint64
	if s.selection == nil && !s.update && s.opt.inspectionPolicy == nil {
		foldBelow = s.threshold
	}
	// Lease shared buffers only after this worker has received a job.
	if owner, ok := r.(interface{ lease() (reader, func()) }); ok && s.selection == nil {
		var release func()
		r, release = owner.lease()
		defer release()
	}
	restoreIOPolicy := beginReaderIOPolicy(s.opt.Gentle)
	defer restoreIOPolicy()
	for ; ok; j, ok = s.q.pop() {
		b := s.pool.Get().(*batch)
		if j.child != "" {
			if j.parent != nil && j.parent.location != nil {
				b.parentPath, j.path = j.parent.location, j.child
			} else {
				j.path = childPath(j.path, []byte(j.child))
			}
		}
		b.dir, b.path, b.entries, b.names, b.err, b.fd = j.dir, j.path, b.entries[:0], b.names[:0], nil, nil
		b.foldBelow, b.folded = foldBelow, smallFiles{}
		b.budget = s.opt.inspectionBudget
		b.directoryMtime = 0
		b.refresh, b.deep = j.refresh, j.deep
		if err := s.ctx.Err(); err != nil {
			b.err = err
		} else {
			b.err = r.readDir(s, j, b)
		}
		j.parent.release()
		// Ordinary listings can run ahead of the builder. Hand off large
		// ones directly so the backlog cannot hold hundreds of them.
		if b.large() {
			s.largeBatches <- b
		} else {
			s.batches <- b
		}
	}
}

// keep wraps an open directory for its subfolders' jobs, or reports false
// when too many are open already.
func (s *Session) keep(fd int) (*dirFD, bool) {
	if s.openFDs.Add(1) > s.fdBudget {
		s.openFDs.Add(-1)
		return nil, false
	}
	d := &dirFD{fd: fd, open: &s.openFDs}
	d.refs.Store(1)
	return d, true
}

func (b *batch) large() bool {
	return len(b.fullBlocks) != 0 || cap(b.entries) > maxPooledEntries || cap(b.names) > maxPooledNames
}

func (s *Session) build() {
	canceled := s.ctx.Done()
read:
	for {
		var b *batch
		select {
		case <-canceled:
			s.pending -= s.q.close()
			canceled = nil
			continue
		case b = <-s.largeBatches:
		case b = <-s.batches:
			// The buffered channel closes after all readers, including
			// senders on the direct handoff, have returned.
			if b == nil {
				break read
			}
		}
		s.apply(b)
		b.fd.release()
		b.fd = nil
		b.parentPath = nil
		if !b.large() {
			s.pool.Put(b)
		}
		s.pending--
		if s.pending == 0 {
			s.q.close()
		}
	}
	if s.update {
		s.t.FinishDirs(append(s.touched, s.removedParents...))
	} else {
		s.t.Finish()
	}
	s.elapsed = time.Since(s.start)
	if s.boundRoot != nil {
		if s.requestContext.Err() == nil {
			observed := s.boundRoot.validate(s.requestContext, s.root)
			if s.scanErr == nil || (errors.Is(s.scanErr, ErrScanRootChanged) && hasSpecificScanRootReason(observed)) {
				s.scanErr = observed
			}
		}
		s.boundRoot.close()
		s.boundCancel()
	}
	close(s.done)
}

func closeFD(fd int) { syscall.Close(fd) }

// fdBudget is how many directories may stay open at once: half the process
// limit, so the rest of ebb (server, history) never runs out.
func fdBudget() int64 {
	var lim syscall.Rlimit
	if err := syscall.Getrlimit(syscall.RLIMIT_NOFILE, &lim); err != nil {
		return 64
	}
	return max(64, min(4096, int64(lim.Cur/2)))
}

func childPath(dir string, name []byte) string {
	if strings.HasSuffix(dir, "/") {
		return dir + string(name)
	}
	return dir + "/" + string(name)
}

func (s *Session) problem(path string, err error) {
	if rest, ok := strings.CutPrefix(path, s.ioRoot); ok && s.ioRoot != s.root {
		path = s.root + rest
	}
	msg := err.Error()
	if pe, ok := err.(*os.PathError); ok {
		msg = pe.Op + ": " + pe.Err.Error()
	}
	s.problems = append(s.problems, Problem{Path: path, Err: msg})
	s.nproblems.Add(1)
}

func (s *Session) apply(b *batch) {
	if b.err != nil {
		if s.boundRoot != nil && s.update && b.dir != s.t.Root() {
			s.rejectBoundUpdate()
			return
		}
		if s.boundRoot != nil && s.scanErr == nil && (b.dir == s.t.Root() || errors.Is(b.err, ErrScanRootChanged)) && s.requestContext.Err() == nil {
			s.scanErr = fmt.Errorf("%w: %v", ErrScanRootChanged, b.err)
			s.boundCancel()
		}
		if errors.Is(b.err, context.Canceled) || errors.Is(b.err, context.DeadlineExceeded) {
			return
		}
		if b.refresh && errors.Is(b.err, fs.ErrNotExist) {
			s.t.Write(func(w *tree.Writer) {
				s.removedParents = append(s.removedParents, w.Node(b.dir).Parent)
				w.Remove(b.dir)
			})
			s.removed = true
			return
		}
		s.t.Write(func(w *tree.Writer) { w.SetFlags(b.dir, tree.FlagDenied) })
		b.resolvePath()
		if !s.ownTrash(b) {
			s.problem(b.path, b.err)
		}
		return
	}
	// A leaf needs no persistent path object. Copy its two components
	// for progress and allocate a parent link only for child jobs.
	s.currentMu.Lock()
	s.current = scanPath{b.parentPath, b.path}
	s.currentMu.Unlock()
	if b.fd != nil && b.foldBelow != 0 {
		b.fd.location = &scanPath{b.parentPath, b.path}
	}
	if s.update {
		s.touched = append(s.touched, b.dir)
	}
	files, bytes := b.folded.count, b.folded.alloc
	complete := s.selection == nil || s.selection.complete(b.path)
	s.t.Write(func(w *tree.Writer) {
		smallN, markers := uint32(b.folded.count), b.folded.markers
		smallAlloc, smallUnique := b.folded.alloc, b.folded.alloc
		smallLogical, smallMtime := b.folded.logical, b.folded.mtime
		// A refresh lists a known folder again: its files are cleared and
		// added back, its subfolders stay unless they are gone.
		var keep map[string]tree.ID
		if b.refresh {
			keep = map[string]tree.ID{}
			for _, c := range w.Children(b.dir) {
				if n := w.Node(c); n.Kind == tree.KindDir {
					keep[n.Name] = c
				}
			}
			if len(w.ClearOwn(b.dir, b.directoryMtime)) > 0 {
				s.removed = true
			}
		}
		for e, name := range b.allEntries {
			selectedPath := ""
			if !complete {
				selectedPath = childPath(b.path, name)
				if !s.selection.contains(selectedPath) {
					continue
				}
			}
			if e.err != 0 {
				if s.boundRoot != nil && s.update {
					s.rejectBoundUpdate()
					return
				}
				b.resolvePath()
				s.problem(childPath(b.path, name), e.err)
				w.SetFlags(b.dir, tree.FlagDenied)
				continue
			}
			if s.boundRoot != nil && (e.mount || e.flags&sfDataless != 0 || e.ext&efIsSyncRoot != 0) {
				s.storageBoundary = true
				if s.update {
					s.rejectBoundUpdate()
					return
				}
			}
			if e.kind == tree.KindDir {
				if s.opt.inspectionPolicy.excludes(string(name)) || s.opt.inspectionPolicy != nil && s.opt.inspectionPolicy.SkipSyncedDirectories && e.ext&efIsSyncRoot != 0 {
					flags := tree.FlagPartial
					if e.ext&efIsSyncRoot != 0 {
						flags |= tree.FlagSyncRoot
					}
					if e.mount {
						flags |= tree.FlagMount
					}
					w.AddDir(b.dir, name, e.mtime, flags)
					w.SetFlags(b.dir, tree.FlagPartial)
					continue
				}
				if n := string(name); strings.HasSuffix(n, ".xcodeproj") || strings.HasSuffix(n, ".xcworkspace") {
					markers |= tree.MarkerXcode
				}
				if id, ok := keep[string(name)]; ok {
					delete(keep, string(name))
					if e.flags&sfDataless != 0 {
						w.SetFlags(id, tree.FlagDenied)
					}
					if b.deep && !e.mount && e.flags&sfDataless == 0 {
						s.push(b, name, id, true, 0)
					}
					continue
				}
				if e.mount {
					w.AddDir(b.dir, name, e.mtime, tree.FlagMount)
					continue
				}
				if e.flags&sfDataless != 0 {
					// An iCloud folder whose contents are not on this Mac:
					// listing it would download it.
					s.onlineOnlyDirs++
					flags := tree.FlagDenied
					if s.selection != nil {
						flags |= tree.FlagPartial
					}
					w.AddDir(b.dir, name, e.mtime, flags)
					continue
				}
				var df tree.Flag
				if !complete && !s.selection.complete(selectedPath) {
					df |= tree.FlagPartial
				}
				if e.ext&efIsSyncRoot != 0 {
					df |= tree.FlagSyncRoot
				}
				s.push(b, name, w.AddDir(b.dir, name, e.mtime, df), false, e.children)
				continue
			}
			markers |= tree.MarkerBit(string(name))
			alloc := e.alloc
			var flags tree.Flag
			if e.flags&sfDataless != 0 {
				alloc = 0
				w.SetFlags(b.dir, tree.FlagDenied)
				if e.kind == tree.KindFile {
					s.onlineOnlyFiles++
				}
				if s.selection != nil {
					// A placeholder is not complete inspection evidence. Keep
					// its own node and the containing folder incomplete, so
					// folding cannot authorize deleting it through a parent.
					flags |= tree.FlagPartial
					w.SetFlags(b.dir, tree.FlagPartial)
				}
			}
			// Explicitly selected small files need their own evidence nodes.
			big := e.alloc >= s.threshold || !complete || flags&tree.FlagPartial != 0 ||
				s.opt.inspectionPolicy != nil && (s.opt.inspectionPolicy.RetainIndividualFiles ||
					e.kind == tree.KindFile && e.logical != 0 && e.logical == s.opt.inspectionPolicy.RetainLogicalSize)
			linked := e.nlink > 1 && e.kind == tree.KindFile
			if linked && w.Linked(e.ino) {
				alloc = 0
				flags |= tree.FlagShared
			}
			unique := alloc
			cloned := e.ext&efMayShareBlocks != 0 && alloc > 0 && e.cloneRefs > 1
			if e.ext&efMayShareBlocks != 0 && alloc > 0 {
				flags |= tree.FlagClone
			}
			if cloned && w.Cloned(e.cloneID) {
				unique = 0
			}
			files++
			bytes += alloc
			// Shared data is charged to the file's own node when it has one,
			// so a single file's reclaimable size accounts for its other copies.
			at := b.dir
			if big {
				at = w.AddFile(b.dir, name, e.kind, alloc, unique, e.logical, e.mtime, flags)
			}
			if linked {
				w.Link(e.ino, e.nlink, e.alloc, at)
			}
			if cloned {
				w.Clone(e.cloneID, e.cloneRefs, e.alloc, at)
			}
			if big {
				continue
			}
			smallN++
			smallAlloc += alloc
			smallUnique += unique
			smallLogical += e.logical
			smallMtime = max(smallMtime, e.mtime)
		}
		if smallN > 0 {
			w.AddSmall(b.dir, smallN, smallAlloc, smallUnique, smallLogical, smallMtime)
		}
		if markers != 0 {
			w.SetMarkers(b.dir, markers)
		}
		for _, id := range keep {
			w.Remove(id)
			s.removed = true
		}
	})
	s.files.Add(files)
	s.bytes.Add(bytes)
}

func (s *Session) rejectBoundUpdate() {
	if s.scanErr == nil && s.requestContext.Err() == nil {
		s.scanErr = ErrBoundUpdateNeedsFull
		s.boundCancel()
	}
}

// ownTrash: a disk's .Trashes cannot be listed, but the folder inside it
// that holds this user's trashed items can, by name.
func (s *Session) ownTrash(b *batch) bool {
	if filepath.Base(b.path) != ".Trashes" || !errors.Is(b.err, fs.ErrPermission) || s.t.Node(b.dir).Parent != s.t.Root() {
		return false
	}
	name := strconv.Itoa(os.Getuid())
	path := childPath(b.path, []byte(name))
	if s.selection != nil && !s.selection.contains(path) {
		return true
	}
	// Lstat: a link here (on a disk anyone could have prepared) is not followed.
	fi, err := os.Lstat(childPath(b.path, []byte(name)))
	if err != nil || !fi.IsDir() {
		return true
	}
	var id tree.ID
	known := false
	s.t.Write(func(w *tree.Writer) {
		for _, c := range w.Children(b.dir) {
			if w.Node(c).Name == name {
				id, known = c, true
				return
			}
		}
		var flags tree.Flag
		if s.selection != nil && !s.selection.complete(path) {
			flags |= tree.FlagPartial
		}
		id = w.AddDir(b.dir, []byte(name), fi.ModTime().Unix(), flags)
	})
	s.push(&batch{path: b.path}, []byte(name), id, known, 0)
	return true
}

// push queues a subfolder of b's folder; refresh lists one already in the tree again, with everything below.
func (s *Session) push(b *batch, name []byte, id tree.ID, refresh bool, children uint32) {
	if s.ctx.Err() != nil {
		return
	}
	s.pending++
	s.dirs.Add(1)
	if b.fd != nil {
		b.fd.refs.Add(1)
	} else {
		// Children beyond the descriptor budget must reopen by path.
		b.resolvePath()
	}
	s.q.push(job{path: b.path, child: string(name), children: children, dir: id, parent: b.fd, refresh: refresh, deep: refresh})
}

func (s *Session) Tree() *tree.Tree { return s.t }

func (s *Session) Progress() Progress {
	p := Progress{Dirs: s.dirs.Load() + s.initialDirs, Files: s.files.Load(), Bytes: s.bytes.Load(), Problems: s.nproblems.Load(), Elapsed: time.Since(s.start)}
	s.currentMu.Lock()
	c := s.current
	s.currentMu.Unlock()
	if c.name != "" {
		p.Path = c.full()
		if rest, ok := strings.CutPrefix(p.Path, s.ioRoot); ok && s.ioRoot != s.root {
			p.Path = s.root + rest
		}
	}
	select {
	case <-s.done:
		p.Done, p.Elapsed = true, s.elapsed
	default:
	}
	return p
}

// Wait blocks until the scan ends; it returns ctx.Err() when it was cancelled.
func (s *Session) Wait() (*Result, error) {
	<-s.done
	if s.scanErr != nil {
		return nil, s.scanErr
	}
	res := &Result{Tree: s.t, Problems: s.problems, Elapsed: s.elapsed, Dirs: s.dirs.Load() + s.initialDirs,
		Files: s.files.Load(), HasStorageBoundaries: s.storageBoundary,
		OnlineOnlyFiles: s.onlineOnlyFiles, OnlineOnlyFolders: s.onlineOnlyDirs}
	return res, s.requestContext.Err()
}

// Scan runs a whole scan, reporting progress every interval when fn is set.
func Scan(ctx context.Context, opt Options, every time.Duration, fn func(Progress)) (*Result, error) {
	s, err := Start(ctx, opt)
	if err != nil {
		return nil, err
	}
	return s.Follow(every, fn)
}

// Follow waits for the session, reporting progress every interval when fn is set.
func (s *Session) Follow(every time.Duration, fn func(Progress)) (*Result, error) {
	if fn != nil && every > 0 {
		tick := time.NewTicker(every)
		defer tick.Stop()
	loop:
		for {
			select {
			case <-s.done:
				break loop
			case <-tick.C:
				fn(s.Progress())
			}
		}
	}
	res, err := s.Wait()
	if fn != nil {
		fn(s.Progress())
	}
	return res, err
}
