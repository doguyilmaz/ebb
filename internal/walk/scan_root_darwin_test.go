package walk

import (
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func boundRootFixture(t *testing.T) (string, string) {
	t.Helper()
	base, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	root := filepath.Join(base, "Selected")
	if err := os.MkdirAll(filepath.Join(root, "Child"), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, "Child", "original.txt"), []byte("owned fixture"), 0600); err != nil {
		t.Fatal(err)
	}
	identity, err := CaptureScanRootIdentity(context.Background(), root)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.HasPrefix(identity, "mac1:") {
		t.Fatalf("missing versioned native identity: %q", identity)
	}
	return root, identity
}

func TestBoundFileReaderStaysOnTheOpenedRoot(t *testing.T) {
	root, identity := boundRootFixture(t)
	relative := filepath.Join("Child", "original.txt")
	if err := os.Symlink("Child", filepath.Join(root, "Linked")); err != nil {
		t.Fatal(err)
	}
	err := WithBoundFileReads(context.Background(), root, identity, func(open func(string) (*os.File, error)) error {
		if file, err := open(filepath.Join("Linked", "original.txt")); err == nil {
			file.Close()
			t.Error("accepted a symlink ancestor")
		}
		if err := os.Rename(root, root+".original"); err != nil {
			return err
		}
		if err := os.MkdirAll(filepath.Join(root, "Child"), 0o700); err != nil {
			return err
		}
		if err := os.WriteFile(filepath.Join(root, relative), []byte("replacement"), 0o600); err != nil {
			return err
		}
		file, err := open(relative)
		if err != nil {
			t.Errorf("opening file on the saved descriptor: %v", err)
			return err
		}
		defer file.Close()
		content, err := io.ReadAll(file)
		if err == nil && string(content) != "owned fixture" {
			t.Errorf("expected original contents, found %q", content)
		}
		return err
	})
	if !errors.Is(err, ErrScanRootChanged) {
		t.Fatalf("bound result should be retired after replacement: %v", err)
	}
}

func TestBoundDirectoryRetiresAnEarlyReadAfterRootReplacement(t *testing.T) {
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	source := filepath.Join(root, "selected")
	if err := os.Mkdir(source, 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(source, "original.txt"), []byte("original"), 0600); err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	identity, err := CaptureScanRootIdentity(ctx, source)
	if err != nil {
		t.Fatal(err)
	}
	earlyExit := errors.New("the requested file was found")
	var visited []string
	err = VisitBoundDirectory(ctx, source, ".", identity, func(entry DirectoryEntry) error {
		visited = append(visited, entry.Name)
		if err := os.Rename(source, source+".original"); err != nil {
			t.Fatal(err)
		}
		if err := os.Mkdir(source, 0700); err != nil {
			t.Fatal(err)
		}
		return earlyExit
	})
	if !errors.Is(err, ErrScanRootChanged) || len(visited) != 1 || visited[0] != "original.txt" {
		t.Fatalf("early read returned %+v, %v", visited, err)
	}
}

func TestBoundScanUsesNativeDirectoryAndVolumeIdentity(t *testing.T) {
	root, identity := boundRootFixture(t)
	s, err := Start(context.Background(), Options{Root: root, ExpectedRootIdentity: identity, maxOpen: 1})
	if err != nil {
		t.Fatal(err)
	}
	result, err := s.Wait()
	if err != nil || result == nil || result.Files != 1 {
		t.Fatalf("bound scan: %+v %v", result, err)
	}
	var st syscall.Stat_t
	if err := syscall.Fstat(s.boundRoot.fd, &st); !errors.Is(err, syscall.EBADF) {
		t.Fatalf("root descriptor not released: %v", err)
	}
	if s.openFDs.Load() != 0 {
		t.Fatalf("child descriptors retained: %d", s.openFDs.Load())
	}
	// Volume UUID participates even when device/inode are otherwise unchanged.
	parts := strings.Split(identity, ":")
	parts[len(parts)-1] = strings.Repeat("0", 32)
	if _, err := Start(context.Background(), Options{Root: root, ExpectedRootIdentity: strings.Join(parts, ":")}); !errors.Is(err, ErrScanRootChanged) {
		t.Fatalf("different volume accepted: %v", err)
	}
	if _, err := Start(context.Background(), Options{Root: root, ExpectedRootIdentity: identity, Reader: "generic"}); !errors.Is(err, ErrScanRootBindingUnsupported) {
		t.Fatalf("generic silently lost binding: %v", err)
	}
	if _, err := Update(context.Background(), result.Tree.Copy(), nil, nil, Options{ExpectedRootIdentity: identity, Reader: "generic"}); !errors.Is(err, ErrScanRootBindingUnsupported) {
		t.Fatalf("generic update silently lost binding: %v", err)
	}
	if _, err := Update(context.Background(), result.Tree.Copy(), []string{root}, nil, Options{ExpectedRootIdentity: identity}); err != nil {
		t.Fatalf("selected root could not be updated: %v", err)
	}
}

func TestBulkReaderOnlyKeepsDescriptorsNeededByChildren(t *testing.T) {
	root, identity := boundRootFixture(t)
	ctx := context.Background()
	for _, mode := range []string{"unbound", "bound"} {
		t.Run(mode, func(t *testing.T) {
			s := newSession(ctx, Options{maxOpen: 2}, tree.New(root), root, root)
			if mode == "bound" {
				bound, err := openBoundScanRoot(root, identity)
				if err != nil {
					t.Fatal(err)
				}
				s.boundRoot = bound
				defer bound.close()
			}
			r := newBulkReader()
			var b batch
			if err := r.readDir(s, job{path: root}, &b); err != nil {
				t.Fatal(err)
			}
			if b.fd == nil {
				t.Fatal("parent directory was closed before its child could be opened")
			}
			parent := b.fd
			defer parent.release()
			b.fd, b.names, b.entries = nil, b.names[:0], b.entries[:0]
			if err := r.readDir(s, job{path: filepath.Join(root, "Child"), parent: parent}, &b); err != nil {
				t.Fatal(err)
			}
			if b.fd != nil {
				b.fd.release()
				t.Fatal("leaf kept a descriptor it cannot pass to a child")
			}
			if len(b.entries) != 1 || string(b.entries[0].nameIn(b.names)) != "original.txt" || s.openFDs.Load() != 1 {
				t.Fatalf("unexpected leaf batch or descriptor count: %d entries, %d open", len(b.entries), s.openFDs.Load())
			}
		})
	}
}

func TestMountedScanRootRequiresTheListedFilesystem(t *testing.T) {
	const path = "/System/Volumes/Data"
	var fs syscall.Statfs_t
	if err := syscall.Statfs(path, &fs); err != nil {
		t.Skipf("no startup data volume: %v", err)
	}
	ctx := context.Background()
	root, err := ObserveMountedScanRoot(ctx, path, fs.Fsid.Val)
	if err != nil || root.Identity == "" || root.Capacity == 0 || root.FS == "" {
		t.Fatalf("could not observe listed mount: %+v %v", root, err)
	}
	wrong := fs.Fsid.Val
	wrong[0] ^= 1
	if _, err := ObserveMountedScanRoot(ctx, path, wrong); !errors.Is(err, ErrScanRootChanged) {
		t.Fatalf("accepted another filesystem at the listed path: %v", err)
	}
	if _, err := ObserveMountedScanRoot(ctx, filepath.Join(path, "Users"), fs.Fsid.Val); !errors.Is(err, ErrScanRootChanged) {
		t.Fatalf("accepted a directory inside the listed filesystem: %v", err)
	}
}

func TestBoundUpdateDoesNotEnterAnUnverifiedReplacement(t *testing.T) {
	root, identity := boundRootFixture(t)
	ctx := context.Background()
	initial, err := Scan(ctx, Options{Root: root, ExpectedRootIdentity: identity}, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	child := filepath.Join(root, "Child")
	if err := os.Rename(child, child+"-old"); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(child+"-old", child); err != nil {
		t.Fatal(err)
	}
	if _, err := Update(ctx, initial.Tree.Copy(), []string{child}, nil, Options{ExpectedRootIdentity: identity}); !errors.Is(err, ErrBoundUpdateNeedsFull) {
		t.Fatalf("unverified changed folder must be read in a new full scan: %v", err)
	}
	if err := os.Rename(root, root+"-old"); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(root, 0700); err != nil {
		t.Fatal(err)
	}
	if _, err := Update(ctx, initial.Tree.Copy(), nil, nil, Options{ExpectedRootIdentity: identity}); !errors.Is(err, ErrScanRootChanged) {
		t.Fatalf("even an empty update must refuse root replacement: %v", err)
	}
}

func TestBoundScanRefusesReplacedMissingAndAliasedRoot(t *testing.T) {
	root, identity := boundRootFixture(t)
	if err := os.Rename(root, root+".old"); err != nil {
		t.Fatal(err)
	}
	if _, err := Start(context.Background(), Options{Root: root, ExpectedRootIdentity: identity}); !errors.Is(err, ErrScanRootChanged) {
		t.Fatal(err)
	}
	if err := os.Mkdir(root, 0700); err != nil {
		t.Fatal(err)
	}
	if _, err := Start(context.Background(), Options{Root: root, ExpectedRootIdentity: identity}); !errors.Is(err, ErrScanRootChanged) {
		t.Fatal(err)
	}
	alias := root + ".alias"
	if err := os.Symlink(root+".old", alias); err != nil {
		t.Fatal(err)
	}
	if _, err := CaptureScanRootIdentity(context.Background(), alias); err == nil {
		t.Fatal("alias was followed")
	}
	if _, err := Start(context.Background(), Options{Root: alias, ExpectedRootIdentity: identity}); !errors.Is(err, ErrScanRootChanged) {
		t.Fatal(err)
	}
}

func TestBoundReaderPathFallbackStaysOnPinnedRootAfterReplacement(t *testing.T) {
	root, identity := boundRootFixture(t)
	bound, err := openBoundScanRoot(root, identity)
	if err != nil {
		t.Fatal(err)
	}
	defer bound.close()
	s := newSession(context.Background(), Options{}, nil, root, root)
	s.boundRoot = bound
	if err := os.Rename(root, root+".old"); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(filepath.Join(root, "Child"), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, "Child", "replacement.txt"), []byte("must not enter scan"), 0600); err != nil {
		t.Fatal(err)
	}
	r := newBulkReader()
	sc := r.takeScratch()
	defer r.putScratch(sc)
	fd, err := sc.open(s, job{path: filepath.Join(root, "Child")})
	if err != nil {
		t.Fatal(err)
	}
	defer syscall.Close(fd)
	var b batch
	if _, err := r.readContext(context.Background(), fd, "owned child", &b, sc); err != nil {
		t.Fatal(err)
	}
	if len(b.entries) != 1 || string(b.entries[0].nameIn(b.names)) != "original.txt" {
		t.Fatalf("fallback escaped pinned root: %+v", b.entries)
	}
	if err := bound.validate(context.Background(), root); !errors.Is(err, ErrScanRootChanged) {
		t.Fatalf("replacement not detected at completion: %v", err)
	}
}

type replacingBoundReader struct {
	next    reader
	replace func()
}

func (r *replacingBoundReader) readDir(s *Session, j job, b *batch) error {
	if r.replace != nil {
		replace := r.replace
		r.replace = nil
		replace()
	}
	return r.next.readDir(s, j, b)
}

func TestBoundScanDoesNotReturnAResultAfterMidScanReplacement(t *testing.T) {
	root, identity := boundRootFixture(t)
	benchReader = &replacingBoundReader{next: newBulkReader(), replace: func() {
		if err := os.Rename(root, root+".old"); err != nil {
			t.Error(err)
			return
		}
		if err := os.Mkdir(root, 0700); err != nil {
			t.Error(err)
		}
	}}
	defer func() { benchReader = nil }()
	s, err := Start(context.Background(), Options{Root: root, ExpectedRootIdentity: identity, Threads: 1, maxOpen: 1})
	if err != nil {
		t.Fatal(err)
	}
	result, err := s.Wait()
	if !errors.Is(err, ErrScanRootChanged) || result != nil {
		t.Fatalf("replaced root published: %+v %v", result, err)
	}
	if s.openFDs.Load() != 0 {
		t.Fatal("retained child descriptors")
	}
}

func TestBoundScanCancellationReleasesAnchorAndPreservesCancellation(t *testing.T) {
	root, identity := boundRootFixture(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	benchReader = &replacingBoundReader{next: newBulkReader(), replace: cancel}
	defer func() { benchReader = nil }()
	s, err := Start(ctx, Options{Root: root, ExpectedRootIdentity: identity, Threads: 1})
	if err != nil {
		t.Fatal(err)
	}
	_, err = s.Wait()
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("cancellation became another result: %v", err)
	}
	var st syscall.Stat_t
	if err := syscall.Fstat(s.boundRoot.fd, &st); !errors.Is(err, syscall.EBADF) {
		t.Fatalf("cancelled root descriptor retained: %v", err)
	}
	if s.openFDs.Load() != 0 {
		t.Fatal("child descriptors retained after cancellation")
	}
}

func TestDescriptorPathsSurviveReopenAndProgress(t *testing.T) {
	root, identity := boundRootFixture(t)
	suffix := filepath.Join("Child", strings.Repeat("nested/", 32), "最後")
	if err := os.MkdirAll(filepath.Join(root, suffix), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, suffix, "leaf"), []byte("data"), 0600); err != nil {
		t.Fatal(err)
	}
	alias := filepath.Join(filepath.Dir(root), "display")
	if err := os.Symlink(root, alias); err != nil {
		t.Fatal(err)
	}
	for _, opt := range []Options{
		{Root: root, ExpectedRootIdentity: identity, maxOpen: 1},
		{Root: root, ExpectedRootIdentity: identity, maxOpen: 64},
		{Root: alias, maxOpen: 1},
		{Root: alias, maxOpen: 64},
	} {
		s, err := Start(context.Background(), opt)
		if err != nil {
			t.Fatal(err)
		}
		res, err := s.Wait()
		if err != nil {
			t.Fatal(err)
		}
		want := filepath.Join(opt.Root, suffix)
		if got := s.Progress().Path; got != want {
			t.Fatalf("reported %q, want %q", got, want)
		}
		id, found := res.Tree.Lookup(want)
		if !found || res.Tree.Node(id).Files != 1 || res.Files != 2 || len(res.Problems) != 0 || s.openFDs.Load() != 0 {
			t.Fatalf("missing leaf or incomplete scan at %s: files=%d problems=%v open=%d", want, res.Files, res.Problems, s.openFDs.Load())
		}
	}
}
