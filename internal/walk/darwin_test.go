//go:build darwin

package walk

import (
	"context"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"syscall"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
	"golang.org/x/sys/unix"
)

func TestDarwinScanReaderCounts(t *testing.T) {
	root := fixture(t)
	bulkDefault := min(8, runtime.NumCPU())
	if runtime.GOARCH == "arm64" {
		bulkDefault = min(4, runtime.NumCPU())
	}
	for _, tc := range []struct {
		name string
		opt  Options
		want int
	}{
		{"bulk default", Options{}, bulkDefault},
		{"generic default", Options{Reader: "generic"}, min(8, runtime.NumCPU())},
		{"explicit bulk count", Options{Threads: 8}, 8},
	} {
		t.Run(tc.name, func(t *testing.T) {
			tc.opt.Root = root
			session, err := Start(context.Background(), tc.opt)
			if err != nil {
				t.Fatal(err)
			}
			result, err := session.Wait()
			if err != nil {
				t.Fatal(err)
			}
			if session.opt.Threads != tc.want || result.Files == 0 || len(result.Problems) != 0 {
				t.Fatalf("workers = %d (want %d), files = %d, problems = %v", session.opt.Threads, tc.want, result.Files, result.Problems)
			}
		})
	}
}

func TestDarwinReaderDiskPolicyLeavesOtherThreadsAlone(t *testing.T) {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	original := currentReaderIOPolicy()
	if original < 0 {
		t.Skip("macOS thread disk policy is unavailable")
	}
	applied, finished := make(chan struct{}), make(chan struct{})
	samples := make(chan int)
	go func() {
		runtime.LockOSThread()
		defer runtime.UnlockOSThread()
		samples <- int(currentReaderIOPolicy())
		<-applied
		samples <- int(currentReaderIOPolicy())
		<-finished
		samples <- int(currentReaderIOPolicy())
	}()
	otherPolicy := <-samples
	restore := beginReaderIOPolicy(true)
	if actual := currentReaderIOPolicy(); actual != readerThrottlePolicy {
		t.Errorf("reader policy = %d, want %d", actual, readerThrottlePolicy)
	}
	close(applied)
	if during := <-samples; during != otherPolicy {
		t.Errorf("another thread's disk policy changed from %d to %d", otherPolicy, during)
	}
	restore()
	if restored := currentReaderIOPolicy(); restored != original {
		t.Errorf("restored disk policy = %d, want %d", restored, original)
	}
	close(finished)
	if after := <-samples; after != otherPolicy {
		t.Errorf("another thread's disk policy ended at %d, want %d", after, otherPolicy)
	}
}

func TestBulkMatchesGeneric(t *testing.T) {
	root := fixture(t)
	g := scan(t, root, generic)
	b := scan(t, root, Options{})
	gr, br := g.Tree.Node(g.Tree.Root()), b.Tree.Node(b.Tree.Root())
	if gr.Alloc != br.Alloc || gr.Files != br.Files || gr.Logical != br.Logical || g.Tree.Len() != b.Tree.Len() {
		t.Fatalf("generic %+v (%d nodes) vs bulk %+v (%d nodes)", gr, g.Tree.Len(), br, b.Tree.Len())
	}
	for _, p := range []string{"proj", "été/with space", "linked/orig", "a/b"} {
		gi, ok1 := g.Tree.Lookup(filepath.Join(root, p))
		bi, ok2 := b.Tree.Lookup(filepath.Join(root, p))
		if !ok1 || !ok2 {
			t.Fatalf("%s: generic %v bulk %v", p, ok1, ok2)
		}
		gn, bn := g.Tree.Node(gi), b.Tree.Node(bi)
		if gn.Alloc != bn.Alloc || gn.Flags != bn.Flags || gn.MaxMtime != bn.MaxMtime || gn.SmallCount != bn.SmallCount {
			t.Fatalf("%s: generic %+v vs bulk %+v", p, gn, bn)
		}
	}
}

func TestWideInspectionPreservesEveryNameAndItsMetadata(t *testing.T) {
	root := t.TempDir()
	// Cross the block limit, then read several more native batches. Hard
	// links keep fixture setup small while varying the recorded file sizes.
	prefix := "潮-" + strings.Repeat("frame-", 12)
	const count = maxBlockEntries + 3500
	names := make([]string, count)
	for i := range names {
		names[i] = prefix + strconv.Itoa(i)
		path := filepath.Join(root, names[i])
		if i < 43 {
			if err := os.WriteFile(path, make([]byte, i), 0600); err != nil {
				t.Fatal(err)
			}
		} else if err := os.Link(filepath.Join(root, names[i%43]), path); err != nil {
			t.Fatal(err)
		}
	}
	policy := InspectionPolicy{RetainIndividualFiles: true, MaxEntries: count, MaxNameBytes: count * 255}
	t.Run("scan across buffer sizes", func(t *testing.T) {
		f, err := os.Open(root)
		if err != nil {
			t.Fatal(err)
		}
		defer f.Close()
		var listing batch
		if err := newBulkReader().read(int(f.Fd()), root, &listing); err != nil {
			t.Fatal(err)
		}
		seen := make(map[string]uint64, count)
		for e, name := range listing.allEntries {
			if _, duplicate := seen[string(name)]; duplicate || e.err != 0 {
				t.Fatalf("unexpected record for %q: %+v", name, e)
			}
			seen[string(name)] = e.logical
		}
		if len(seen) != count {
			t.Fatalf("got %d records, want %d", len(seen), count)
		}
		for i, name := range names {
			if size, ok := seen[name]; !ok || size != uint64(i%43) {
				t.Fatalf("file %q: found=%t logical=%d want=%d", name, ok, size, i%43)
			}
		}
	})
	result, err := InspectWithPolicy(context.Background(), Options{Root: root}, []string{root}, policy, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	if result.Files != count || len(result.Problems) != 0 {
		t.Fatalf("files=%d problems=%v", result.Files, result.Problems)
	}
	// Lookup each row in one traversal. A path lookup for every file would
	// scan the same wide sibling list repeatedly.
	children := result.Tree.Children(result.Tree.Root())
	if len(children) != count {
		t.Fatalf("got %d children, want %d", len(children), count)
	}
	seen := make(map[string]uint64, count)
	for _, id := range children {
		n := result.Tree.Node(id)
		seen[n.Name] = n.Logical
	}
	for i, name := range names {
		if size, ok := seen[name]; !ok || size != uint64(i%43) {
			t.Fatalf("file %q: found=%t logical=%d want=%d", name, ok, size, i%43)
		}
	}
	policy.MaxEntries--
	if partial, err := InspectWithPolicy(context.Background(), Options{Root: root}, []string{root}, policy, 0, nil); partial != nil || !errors.Is(err, ErrInspectionLimit) {
		t.Fatalf("over-budget inspection returned a tree=%t, error=%v", partial != nil, err)
	}
}

func TestBulkPermissionAndOddNames(t *testing.T) {
	root := t.TempDir()
	names := []string{"new\nline", strings.Repeat("y", 255), "日本語"}
	for _, n := range names {
		mkfile(t, filepath.Join(root, n), 2<<20)
	}
	res := scan(t, root, Options{})
	for _, n := range names {
		if _, ok := res.Tree.Lookup(filepath.Join(root, n)); !ok {
			t.Fatalf("bulk lost %q", n)
		}
	}
}

func TestCloneUniqueBytes(t *testing.T) {
	root := t.TempDir()
	mkfile(t, filepath.Join(root, "orig"), 8<<20)
	if err := exec.Command("cp", "-c", filepath.Join(root, "orig"), filepath.Join(root, "clone")).Run(); err != nil {
		t.Skip("cp -c unsupported here")
	}
	res := scan(t, root, Options{})
	n := res.Tree.Node(res.Tree.Root())
	if n.Alloc < 16<<20 {
		t.Fatalf("allocated should count both copies: %d", n.Alloc)
	}
	if n.Unique >= 16<<20 {
		t.Fatalf("unique must drop shared blocks: %d", n.Unique)
	}
	id, _ := res.Tree.Lookup(filepath.Join(root, "clone"))
	if res.Tree.Node(id).Flags&tree.FlagClone == 0 {
		t.Fatalf("clone flag missing: %+v", res.Tree.Node(id))
	}
}

func TestSparseFileUsesAllocatedBlocks(t *testing.T) {
	root := t.TempDir()
	f, err := os.Create(filepath.Join(root, "sparse"))
	if err != nil {
		t.Fatal(err)
	}
	const logical = 64 << 20
	if err := f.Truncate(logical); err != nil {
		f.Close()
		t.Fatal(err)
	}
	if _, err := f.WriteAt([]byte{1}, logical-1); err != nil {
		f.Close()
		t.Fatal(err)
	}
	if err := f.Close(); err != nil {
		t.Fatal(err)
	}
	for _, reader := range []string{"generic", ""} {
		res := scan(t, root, Options{Reader: reader})
		n := res.Tree.Node(res.Tree.Root())
		if n.Logical != logical || n.Alloc >= 1<<20 || n.Files != 1 {
			t.Fatalf("reader %q: logical=%d allocated=%d files=%d", reader, n.Logical, n.Alloc, n.Files)
		}
	}
}

func TestMountedFAT32Allocation(t *testing.T) {
	if os.Getenv("EBB_TEST_FAT32") != "1" {
		t.Skip("set EBB_TEST_FAT32=1 to attach a temporary FAT32 image")
	}
	base, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	image, mount := filepath.Join(base, "owned.sparseimage"), filepath.Join(base, "volume")
	hdi := func(args ...string) {
		t.Helper()
		if output, err := exec.Command("/usr/bin/hdiutil", args...).CombinedOutput(); err != nil {
			t.Fatalf("hdiutil %s: %v\n%s", args[0], err, output)
		}
	}
	hdi("create", "-size", "96m", "-fs", "MS-DOS FAT32", "-volname", "EBBFATTEST", "-type", "SPARSE", image)
	hdi("attach", "-nobrowse", "-mountpoint", mount, image)
	t.Cleanup(func() { hdi("detach", mount) })

	root := filepath.Join(mount, "Files")
	if err := os.Mkdir(root, 0700); err != nil {
		t.Fatal(err)
	}
	large, small, empty := "Large file 日本語.bin", "Small.bin", "Empty.bin"
	files := map[string]int{large: 2<<20 + 9, small: 709, empty: 0}
	want := make(map[string]fields)
	for name, size := range files {
		path := filepath.Join(root, name)
		mkfile(t, path, size)
		var st syscall.Stat_t
		if err := syscall.Lstat(path, &st); err != nil {
			t.Fatal(err)
		}
		want[name] = statFields(&st)
	}
	if want[large].alloc <= 2<<20 || want[small].alloc == 0 || want[empty].alloc != 0 {
		t.Fatalf("unexpected fixture allocation %+v", want)
	}

	ctx := context.Background()
	identity, err := CaptureScanRootIdentity(ctx, mount)
	if err != nil {
		t.Fatal(err)
	}
	result := scan(t, mount, Options{ExpectedRootIdentity: identity})
	path := filepath.Join(root, large)
	id, ok := result.Tree.Lookup(path)
	if !ok || len(result.Problems) != 0 {
		t.Fatalf("missing allocated file %q or scan problems: %v", path, result.Problems)
	}
	if node := result.Tree.Node(id); node.Alloc != want[large].alloc || node.Logical != want[large].logical {
		t.Fatalf("wrong allocation in stored file: %+v, want %+v", node, want[large])
	}
	dir, ok := result.Tree.Lookup(root)
	total := want[large].alloc + want[small].alloc
	// macOS may create sidecar files alongside the fixtures on this volume.
	if node := result.Tree.Node(dir); !ok || node.Alloc < total || node.SmallAlloc < want[small].alloc {
		t.Errorf("directory dropped fixture allocation: found %v, node %+v, want at least %d allocated bytes", ok, node, total)
	}

	observed := 0
	err = VisitBoundDirectory(ctx, mount, "Files", identity, func(entry DirectoryEntry) error {
		if expected, found := want[entry.Name]; found {
			observed++
			if entry.Err != nil || entry.Alloc != expected.alloc || entry.Logical != expected.logical {
				t.Errorf("wrong live metadata: %+v, want %+v", entry, expected)
			}
		}
		return nil
	})
	if err != nil || observed != len(want) {
		t.Fatalf("live read saw %d of %d files: %v", observed, len(want), err)
	}
}

func TestDuMatches(t *testing.T) {
	goroot, err := exec.Command("go", "env", "GOROOT").Output()
	if err != nil {
		t.Skip("go unavailable")
	}
	root := strings.TrimSpace(string(goroot))
	out, err := exec.Command("du", "-skx", root).Output()
	if err != nil {
		t.Skip("du unavailable")
	}
	duKB, _ := strconv.ParseUint(strings.Fields(string(out))[0], 10, 64)
	res := scan(t, root, Options{})
	gotKB := res.Tree.Node(res.Tree.Root()).Alloc / 1024
	diff := float64(int64(gotKB)-int64(duKB)) / float64(duKB)
	if diff > 0.01 || diff < -0.01 {
		t.Fatalf("ebb %d KB vs du %d KB (%.2f%%)", gotKB, duKB, diff*100)
	}
}

func TestBulkPermissionDenied(t *testing.T) {
	root := t.TempDir()
	locked := filepath.Join(root, "locked")
	mkfile(t, filepath.Join(locked, "x"), 2<<20)
	if err := os.Chmod(locked, 0); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { os.Chmod(locked, 0o755) })
	res := scan(t, root, Options{})
	id, ok := res.Tree.Lookup(locked)
	if !ok || res.Tree.Node(id).Flags&tree.FlagDenied == 0 || len(res.Problems) != 1 || res.Problems[0].Path != locked {
		t.Fatalf("bulk reader: %v %+v", ok, res.Problems)
	}
}

func TestOwnTrashOnAnUnlistableTrashes(t *testing.T) {
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	mine := filepath.Join(root, ".Trashes", strconv.Itoa(os.Getuid()))
	if err := os.MkdirAll(mine, 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(mine, "old.mov"), make([]byte, 3<<20), 0o644); err != nil {
		t.Fatal(err)
	}
	// As on a real disk: anyone may enter .Trashes, nobody may list it.
	trashes := filepath.Join(root, ".Trashes")
	if err := os.Chmod(trashes, 0o1333); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { os.Chmod(trashes, 0o755) })
	res := scan(t, root, Options{})
	id, ok := res.Tree.Lookup(mine)
	if !ok || res.Tree.Node(id).Files != 1 || res.Tree.Node(id).Alloc < 3<<20 {
		t.Fatalf("own trash not read: found %v", ok)
	}
	for _, p := range res.Problems {
		if strings.Contains(p.Path, ".Trashes") {
			t.Fatalf("reported as unreadable: %+v", p)
		}
	}
}

func TestOwnTrashLinkIsNotFollowed(t *testing.T) {
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	elsewhere := filepath.Join(root, "elsewhere")
	os.MkdirAll(elsewhere, 0o755)
	os.WriteFile(filepath.Join(elsewhere, "doc"), make([]byte, 1<<20), 0o644)
	trashes := filepath.Join(root, ".Trashes")
	os.Mkdir(trashes, 0o755)
	if err := os.Symlink(elsewhere, filepath.Join(trashes, strconv.Itoa(os.Getuid()))); err != nil {
		t.Fatal(err)
	}
	os.Chmod(trashes, 0o1333)
	t.Cleanup(func() { os.Chmod(trashes, 0o755) })
	res := scan(t, root, Options{})
	if _, ok := res.Tree.Lookup(filepath.Join(trashes, strconv.Itoa(os.Getuid()), "doc")); ok {
		t.Fatal("followed a link in .Trashes")
	}
}

func TestBulkReadHonorsCancellationBeforeTheNextNativeBatch(t *testing.T) {
	root, err := filepath.EvalSymlinks(fixture(t))
	if err != nil {
		t.Fatal(err)
	}
	fd, err := syscall.Open(root, openFlags, 0)
	if err != nil {
		t.Fatal(err)
	}
	defer syscall.Close(fd)
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	batch := &batch{}
	reader := newBulkReader()
	sc := reader.takeScratch()
	defer reader.putScratch(sc)
	hasChildDirectory, err := reader.readContext(ctx, fd, root, batch, sc)
	if !errors.Is(err, context.Canceled) || len(batch.entries) != 0 || hasChildDirectory {
		t.Fatalf("canceled read continued: %d entries, child directory %t, %v", len(batch.entries), hasChildDirectory, err)
	}
}

func TestBulkScratchSurvivesGCAndSeparatesConcurrentReads(t *testing.T) {
	reader := newBulkReader()
	first, second := reader.takeScratch(), reader.takeScratch()
	if first == second {
		t.Fatal("active readers share a native buffer")
	}
	reader.putScratch(first)
	reader.putScratch(second)
	runtime.GC()
	reused := reader.takeScratch()
	if reused != second {
		t.Fatal("native buffers did not survive collection during the scan")
	}
	if got := reader.takeScratch(); got != first {
		t.Fatal("second active reader did not reuse the remaining buffer")
	}
}

func TestRefreshAPFSCloneMembership(t *testing.T) {
	for _, split := range []bool{false, true} {
		t.Run(strconv.FormatBool(split), func(t *testing.T) {
			root := t.TempDir()
			left, right := filepath.Join(root, "a"), filepath.Join(root, "a")
			if split {
				right = filepath.Join(root, "b")
			}
			src := filepath.Join(left, "source")
			mkfile(t, src, 256<<10)
			if err := os.MkdirAll(right, 0700); err != nil {
				t.Fatal(err)
			}
			copyPath := filepath.Join(right, "copy")
			if err := exec.Command("cp", "-c", src, copyPath).Run(); err != nil {
				t.Skip("clone unavailable")
			}
			old := scan(t, root, Options{}).Tree
			if old.Node(0).Unique >= old.Node(0).Alloc {
				t.Skip("volume did not expose shared extents")
			}
			if err := os.Remove(src); err != nil {
				t.Fatal(err)
			}
			got, err := Update(context.Background(), old, []string{left}, nil, Options{})
			if err != nil {
				t.Fatal(err)
			}
			want := scan(t, root, Options{}).Tree
			sameTree(t, got.Tree, want)
			if got.Tree.Reclaimable(0) != want.Reclaimable(0) {
				t.Fatal("wrong reclaimable size after removing a clone")
			}
		})
	}
}

func TestFoldedBatchPreservesMixedListing(t *testing.T) {
	root := t.TempDir()
	for i := range 600 {
		mkfile(t, filepath.Join(root, strings.Repeat("x", 96)+strconv.Itoa(i)), 0)
	}
	mkfile(t, filepath.Join(root, "package.json"), 200)
	mkfile(t, filepath.Join(root, "large"), 2<<20)
	mkfile(t, filepath.Join(root, "original"), 100)
	if err := os.Link(filepath.Join(root, "original"), filepath.Join(root, "hardlink")); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink("original", filepath.Join(root, "link")); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(filepath.Join(root, "folder"), 0700); err != nil {
		t.Fatal(err)
	}
	read := func(fold bool) (tree.Node, Progress) {
		t.Helper()
		f, err := os.Open(root)
		if err != nil {
			t.Fatal(err)
		}
		defer f.Close()
		s := newSession(context.Background(), Options{}, tree.New(root), root, root)
		b := &batch{path: root, dir: s.t.Root()}
		if fold {
			b.foldBelow = s.threshold
		}
		r := newBulkReader()
		r.apfsBatch.Store(fold)
		if err := r.read(int(f.Fd()), root, b); err != nil {
			t.Fatal(err)
		}
		if fold {
			if b.folded.count < 600 || b.folded.markers&tree.MarkerBit("package.json") == 0 {
				t.Fatalf("small files and project marker: %+v", b.folded)
			}
			kept := map[string]bool{}
			for _, name := range b.allEntries {
				kept[string(name)] = true
			}
			for _, name := range []string{"folder", "original", "hardlink", "large", "link"} {
				if !kept[name] {
					t.Fatalf("%q missing from retained entries", name)
				}
			}
		}
		s.apply(b)
		s.q.close()
		return s.t.Node(s.t.Root()), s.Progress()
	}
	want, wp := read(false)
	got, gp := read(true)
	if got != want || gp.Bytes != wp.Bytes || gp.Files != wp.Files || gp.Problems != 0 || gp.Dirs != wp.Dirs {
		t.Fatalf("folded %+v (%+v), full %+v (%+v)", got, gp, want, wp)
	}
}

func TestAPFSBatchMatchesFullCloneMetadata(t *testing.T) {
	root := t.TempDir()
	base := filepath.Join(root, "source")
	mkfile(t, base, 16384)
	for i := range 800 {
		name := filepath.Join(root, "clone e\u0301 "+strconv.Itoa(i))
		if err := unix.Clonefile(base, name, 0); err != nil {
			if i == 0 && errors.Is(err, syscall.ENOTSUP) {
				t.Skip("requires clonefile")
			}
			t.Fatal(err)
		}
	}
	for i := range 450 {
		mkfile(t, filepath.Join(root, "plain "+strconv.Itoa(i)), 300)
	}
	if err := os.Link(base, filepath.Join(root, "another name")); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(base, filepath.Join(root, "link")); err != nil {
		t.Fatal(err)
	}
	read := func(selective bool) map[string]entry {
		t.Helper()
		f, err := os.Open(root)
		if err != nil {
			t.Fatal(err)
		}
		defer f.Close()
		r := newBulkReader()
		r.apfsBatch.Store(selective)
		b := &batch{foldBelow: 1}
		if err := r.read(int(f.Fd()), root, b); err != nil {
			t.Fatal(err)
		}
		got := map[string]entry{}
		for e, name := range b.allEntries {
			v := *e
			v.nameOff = 0
			// Single-owner files have no clone group to compare.
			if v.ext&efMayShareBlocks == 0 {
				if v.cloneRefs > 1 {
					t.Fatalf("unmarked shared file: %q", name)
				}
				v.cloneID, v.cloneRefs = 0, 0
			}
			if _, ok := got[string(name)]; ok {
				t.Fatal("duplicate directory entry")
			}
			got[string(name)] = v
		}
		return got
	}
	full, quick := read(false), read(true)
	if len(full) != 1253 || len(quick) != len(full) {
		t.Fatalf("full %d, selective %d", len(full), len(quick))
	}
	for path, want := range full {
		if got := quick[path]; got != want {
			t.Fatalf("metadata mismatch at %q: %+v, want %+v", path, got, want)
		}
	}
	all := scan(t, root, Options{Threads: 1, SmallThreshold: 1})
	fast := scan(t, root, Options{Threads: 4, SmallThreshold: 1})
	sameTree(t, fast.Tree, all.Tree)
	for _, id := range all.Tree.Children(all.Tree.Root()) {
		other, ok := fast.Tree.Lookup(all.Tree.Path(id))
		if !ok || all.Tree.Reclaimable(id) != fast.Tree.Reclaimable(other) {
			t.Fatalf("changed reclaimable size at %s", all.Tree.Path(id))
		}
	}
}
