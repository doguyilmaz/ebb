package walk

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"syscall"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/tree"
)

var generic = Options{Reader: "generic"}

func TestQueueReleasesPoppedJobs(t *testing.T) {
	q := newQueue()
	parent := &dirFD{}
	first := job{path: "/wide/first", parent: parent}
	second := job{path: "/wide/second", parent: parent, refresh: true}
	q.push(first)
	q.push(second)
	for _, want := range []job{second, first} {
		if got, ok := q.pop(); !ok || got != want {
			t.Fatalf("pop = %+v, %v; want %+v", got, ok, want)
		}
		if slot := q.jobs[:cap(q.jobs)][len(q.jobs)]; slot != (job{}) {
			t.Fatalf("popped slot still retains %+v", slot)
		}
	}
	q.close()
	if _, ok := q.pop(); ok {
		t.Fatal("closed empty queue returned another job")
	}
}

func scan(t *testing.T, root string, opt Options) *Result {
	t.Helper()
	opt.Root = root
	res, err := Scan(context.Background(), opt, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	return res
}

func TestScanTotalsAndSmallFolding(t *testing.T) {
	root := t.TempDir()
	mkfile(t, filepath.Join(root, "a", "big"), 3<<20)
	for i := 0; i < 5; i++ {
		mkfile(t, filepath.Join(root, "a", fmt.Sprintf("s%d", i)), 1000)
	}
	res := scan(t, root, generic)
	a, ok := res.Tree.Lookup(filepath.Join(root, "a"))
	if !ok {
		t.Fatal("a missing")
	}
	n := res.Tree.Node(a)
	if n.Files != 6 || n.SmallCount != 5 || len(res.Tree.Children(a)) != 1 {
		t.Fatalf("%+v children=%d", n, len(res.Tree.Children(a)))
	}
	if n.Alloc < 3<<20 {
		t.Fatalf("alloc %d", n.Alloc)
	}
	if res.Dirs != 2 || res.Files != 6 {
		t.Fatalf("counts dirs=%d files=%d", res.Dirs, res.Files)
	}
}

func TestScanPermissionDenied(t *testing.T) {
	root := t.TempDir()
	locked := filepath.Join(root, "locked")
	mkfile(t, filepath.Join(locked, "x"), 2<<20)
	if err := os.Chmod(locked, 0); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { os.Chmod(locked, 0o755) })
	res := scan(t, root, generic)
	id, ok := res.Tree.Lookup(locked)
	if !ok || res.Tree.Node(id).Flags&tree.FlagDenied == 0 || len(res.Problems) != 1 {
		t.Fatalf("denied dir not reported: ok=%v problems=%v", ok, res.Problems)
	}
	if res.Problems[0].Path != locked {
		t.Fatalf("problem path %q", res.Problems[0].Path)
	}
}

func TestScanOddNames(t *testing.T) {
	root := t.TempDir()
	names := []string{"été", "with space", "new\nline", strings.Repeat("x", 255)}
	for _, n := range names {
		mkfile(t, filepath.Join(root, n), 2<<20)
	}
	res := scan(t, root, generic)
	for _, n := range names {
		if _, ok := res.Tree.Lookup(filepath.Join(root, n)); !ok {
			t.Fatalf("missing %q", n)
		}
	}
}

func TestScanPathTooLong(t *testing.T) {
	root := t.TempDir()
	r, err := os.OpenRoot(root)
	if err != nil {
		t.Fatal(err)
	}
	depth := len(root)
	for depth < 1200 {
		name := strings.Repeat("d", 200)
		if err := r.Mkdir(name, 0o755); err != nil {
			t.Skipf("cannot build deep path: %v", err)
		}
		next, err := r.OpenRoot(name)
		if err != nil {
			t.Skipf("cannot descend: %v", err)
		}
		r.Close()
		r = next
		depth += 201
	}
	r.Close()
	res := scan(t, root, generic)
	if len(res.Problems) == 0 {
		t.Fatal("a path beyond PATH_MAX must surface as a problem, not vanish")
	}
}

func TestScanSymlinkLoopNotFollowed(t *testing.T) {
	root := fixture(t)
	res := scan(t, root, generic)
	id, ok := res.Tree.Lookup(filepath.Join(root, "loop"))
	if ok && res.Tree.Node(id).Kind == tree.KindDir {
		t.Fatal("symlink followed")
	}
}

func TestScanHardlinksOnce(t *testing.T) {
	root := t.TempDir()
	mkfile(t, filepath.Join(root, "orig"), 4<<20)
	if err := os.Link(filepath.Join(root, "orig"), filepath.Join(root, "copy")); err != nil {
		t.Fatal(err)
	}
	res := scan(t, root, generic)
	if got := res.Tree.Node(res.Tree.Root()).Alloc; got > 4<<20+64<<10 {
		t.Fatalf("hardlink counted twice: %d", got)
	}
}

func TestScanProjectMarker(t *testing.T) {
	root := fixture(t)
	res := scan(t, root, generic)
	id, _ := res.Tree.Lookup(filepath.Join(root, "proj"))
	if res.Tree.Node(id).Flags&tree.FlagProject == 0 {
		t.Fatal("package.json must flag the project")
	}
	a, _ := res.Tree.Lookup(filepath.Join(root, "a"))
	if res.Tree.Node(a).Flags&tree.FlagProject != 0 {
		t.Fatal("a is not a project")
	}
}

func manyDirs(t *testing.T, n int) string {
	t.Helper()
	root := t.TempDir()
	for i := 0; i < n; i++ {
		if err := os.MkdirAll(filepath.Join(root, fmt.Sprintf("p%d", i%50), fmt.Sprintf("d%d", i)), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	return root
}

func TestScanCancel(t *testing.T) {
	root := manyDirs(t, 5000)
	ctx, cancel := context.WithCancel(context.Background())
	s, err := Start(ctx, Options{Root: root, Reader: "generic", Threads: 2})
	if err != nil {
		t.Fatal(err)
	}
	cancel()
	done := make(chan error, 1)
	go func() { _, err := s.Wait(); done <- err }()
	select {
	case err := <-done:
		if !errors.Is(err, context.Canceled) {
			t.Fatalf("want context.Canceled, got %v", err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("cancel did not stop the scan")
	}
}

func TestScanLiveReads(t *testing.T) {
	root := manyDirs(t, 3000)
	s, err := Start(context.Background(), Options{Root: root, Reader: "generic"})
	if err != nil {
		t.Fatal(err)
	}
	var wg sync.WaitGroup
	stop := make(chan struct{})
	wg.Add(1)
	go func() {
		defer wg.Done()
		for {
			select {
			case <-stop:
				return
			default:
				_ = s.Tree().Node(s.Tree().Root())
				_ = s.Progress()
			}
		}
	}()
	res, err := s.Wait()
	close(stop)
	wg.Wait()
	if err != nil || res.Dirs != 3051 {
		t.Fatalf("dirs=%d err=%v", res.Dirs, err)
	}
}

func TestScanRootMustBeDir(t *testing.T) {
	root := t.TempDir()
	mkfile(t, filepath.Join(root, "f"), 10)
	if _, err := Start(context.Background(), Options{Root: filepath.Join(root, "f")}); err == nil {
		t.Fatal("a file root must be rejected")
	}
}

func TestScanHardlinkedFileTargetReclaimable(t *testing.T) {
	root := t.TempDir()
	mkfile(t, filepath.Join(root, "a", "vm.img"), 4<<20)
	os.MkdirAll(filepath.Join(root, "b"), 0o755)
	if err := os.Link(filepath.Join(root, "a", "vm.img"), filepath.Join(root, "b", "vm.img")); err != nil {
		t.Fatal(err)
	}
	for _, opt := range []Options{generic, {}} {
		res := scan(t, root, opt)
		for _, p := range []string{"a/vm.img", "b/vm.img"} {
			id, _ := res.Tree.Lookup(filepath.Join(root, p))
			if got := res.Tree.Reclaimable(id); got != 0 {
				t.Fatalf("reader %q: deleting %s alone frees nothing while the other link lives, got %d", opt.Reader, p, got)
			}
		}
		if got := res.Tree.Reclaimable(res.Tree.Root()); got < 4<<20 {
			t.Fatalf("both links inside the root: %d", got)
		}
	}
}

func TestScanThroughSymlinkedRoot(t *testing.T) {
	real := t.TempDir()
	mkfile(t, filepath.Join(real, "d", "f"), 2<<20)
	link := filepath.Join(t.TempDir(), "alias")
	if err := os.Symlink(real, link); err != nil {
		t.Fatal(err)
	}
	for _, opt := range []Options{generic, {}} {
		res := scan(t, link, opt)
		if _, ok := res.Tree.Lookup(filepath.Join(link, "d", "f")); !ok || res.Files != 1 {
			t.Fatalf("reader %q: root given as a symlink must still scan under its own name: files=%d problems=%v", opt.Reader, res.Files, res.Problems)
		}
	}
}

func TestScanReleasesDirectories(t *testing.T) {
	root := fixture(t)
	full := scanFiles(t, root, 0)
	if got := scanFiles(t, root, 1); got != full {
		t.Fatalf("with one spare descriptor the scan sees %d files, with plenty %d", got, full)
	}
}

// scanFiles scans root with at most budget directories kept open (0: the
// default) and checks that every one of them was closed again.
func scanFiles(t *testing.T, root string, budget int64) uint64 {
	t.Helper()
	s, err := Start(context.Background(), Options{Root: root, maxOpen: budget})
	if err != nil {
		t.Fatal(err)
	}
	res, err := s.Wait()
	if err != nil {
		t.Fatal(err)
	}
	if n := s.openFDs.Load(); n != 0 {
		t.Fatalf("%d directories still open after the scan", n)
	}
	return res.Files
}

func TestQueueKeepsWidestDirectoryReady(t *testing.T) {
	q := newQueue()
	for _, j := range []job{{child: "small", children: 50}, {child: "wide", children: 20000}, {child: "larger", children: 30000}, {child: "unknown"}, {child: "other", children: 1024}} {
		q.push(j)
	}
	first, ok := q.pop()
	if !ok || first.child != "larger" {
		t.Fatalf("first job = %+v", first)
	}
	remaining := map[string]bool{"small": true, "wide": true, "unknown": true, "other": true}
	for len(remaining) > 0 {
		if len(q.jobs) == 0 {
			t.Fatalf("lost jobs: %v", remaining)
		}
		j, _ := q.pop()
		if !remaining[j.child] {
			t.Fatalf("unexpected job: %+v", j)
		}
		delete(remaining, j.child)
	}
	if n := q.close(); n != 0 {
		t.Fatalf("extra jobs: %d", n)
	}
}

func TestDescriptorErrorsKeepFullDisplayPaths(t *testing.T) {
	s := newSession(context.Background(), Options{}, tree.New("/visible"), "/visible", "/actual")
	parent := &scanPath{parent: &scanPath{name: "/actual"}, name: "parent"}
	s.apply(&batch{parentPath: parent, path: "child", err: os.ErrNotExist})
	listing := &batch{parentPath: parent, path: "other", names: []byte("one.two"), entries: []entry{
		{nameLen: 3, err: syscall.EIO}, {nameOff: 4, nameLen: 3, err: syscall.EIO},
	}}
	s.apply(listing)
	want := []string{"/visible/parent/child", "/visible/parent/other/one", "/visible/parent/other/two"}
	if len(s.problems) != len(want) {
		t.Fatal(s.problems)
	}
	for i, path := range want {
		if s.problems[i].Path != path {
			t.Fatalf("got %q, want %q", s.problems[i].Path, path)
		}
	}
	if got := s.Progress().Path; got != "/visible/parent/other" {
		t.Fatal(got)
	}
}

type oversizedListing struct {
	read chan struct{}
}

func (r oversizedListing) readDir(_ *Session, _ job, b *batch) error {
	b.names = make([]byte, 0, maxPooledNames+1)
	b.folded = smallFiles{count: 1, alloc: 4096, logical: 15}
	close(r.read)
	return nil
}

func TestLargeListingHandoffDrainsOnStop(t *testing.T) {
	for _, stop := range []bool{false, true} {
		ctx, cancel := context.WithCancel(t.Context())
		s := newSession(ctx, Options{Threads: 1}, tree.New("/root"), "/root", "/root")
		s.pending = 1
		s.q.push(job{path: "/root", dir: s.t.Root()})
		r := oversizedListing{read: make(chan struct{})}
		go func() {
			s.work(r)
			close(s.batches)
		}()
		<-r.read
		if stop {
			cancel()
		}
		go s.build()
		select {
		case <-s.done:
		case <-time.After(5 * time.Second):
			t.Fatal("builder did not drain the direct handoff")
		}
		res, err := s.Wait()
		cancel()
		if stop {
			if !errors.Is(err, context.Canceled) {
				t.Fatalf("stop: %v", err)
			}
		} else if err != nil || res.Files != 1 || res.Tree.Node(0).Alloc != 4096 || s.Progress().Path != "/root" {
			t.Fatalf("handoff: %v, %+v", err, s.Progress())
		}
	}
}
