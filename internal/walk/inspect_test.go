package walk

import (
	"bytes"
	"context"
	"errors"
	"io/fs"
	"os"
	"path/filepath"
	"strconv"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestInspectSkipsUnselectedSubtreesAndRecordsSelectedSmallFiles(t *testing.T) {
	for _, reader := range []string{"generic", ""} {
		t.Run("reader="+reader, func(t *testing.T) {
			root := t.TempDir()
			app := filepath.Join(root, "Applications", "Studio.app")
			pref := filepath.Join(root, "Library", "Preferences", "com.example.Studio.plist")
			mkfile(t, filepath.Join(app, "Contents", "Info.plist"), 512)
			mkfile(t, filepath.Join(app, "Contents", "executable"), 4096)
			mkfile(t, pref, 512)
			mkfile(t, pref+".other", 512)
			mkfile(t, filepath.Join(root, "Applications", "Studio.app-other", "unrelated"), 4096)
			mkfile(t, filepath.Join(root, "Unrelated", "large"), 2<<20)
			res, err := Inspect(context.Background(), Options{Root: root, Reader: reader, Threads: 2}, []string{app, pref}, 0, nil)
			if err != nil {
				t.Fatal(err)
			}
			if res.Files != 3 || res.Dirs != 6 || len(res.Problems) != 0 {
				t.Fatalf("unexpected selected totals: %+v", res)
			}
			for _, path := range []string{root, filepath.Dir(app), filepath.Dir(filepath.Dir(pref)), filepath.Dir(pref)} {
				id, ok := res.Tree.Lookup(path)
				if !ok || res.Tree.Node(id).Flags&tree.FlagPartial == 0 {
					t.Fatalf("ancestor is not partial: %s", path)
				}
			}
			id, ok := res.Tree.Lookup(app)
			if !ok || res.Tree.Node(id).Flags&tree.FlagPartial != 0 {
				t.Fatal("selected subtree must be complete")
			}
			file, ok := res.Tree.Lookup(pref)
			if !ok || res.Tree.Node(file).Kind != tree.KindFile {
				t.Fatal("selected small file needs an individual node")
			}
			for _, excluded := range []string{pref + ".other", filepath.Join(root, "Unrelated"), app + "-other"} {
				if _, ok := res.Tree.Lookup(excluded); ok {
					t.Fatalf("unselected path entered tree: %s", excluded)
				}
			}
			var output bytes.Buffer
			if err := res.Tree.Save(&output); err == nil || output.Len() != 0 {
				t.Fatal("inspection was published as a complete snapshot")
			}
			if _, err := Update(context.Background(), res.Tree, []string{root}, nil, Options{}); err == nil {
				t.Fatal("inspection accepted an incremental expansion")
			}
		})
	}
}

func TestInspectRejectsEmptyOutsideAndUncleanSelections(t *testing.T) {
	root := t.TempDir()
	for _, paths := range [][]string{nil, {}, {root + "/../escape"}, {filepath.Dir(root)}, {"relative"}, {root + "/bad\x00name"}} {
		if _, err := Inspect(context.Background(), Options{Root: root}, paths, 0, nil); err == nil {
			t.Fatalf("accepted selection %q", paths)
		}
	}
}

func TestInspectDoesNotFollowSelectedSymlinkAncestors(t *testing.T) {
	root := t.TempDir()
	mkfile(t, filepath.Join(root, "other", "secret"), 512)
	link := filepath.Join(root, "alias")
	if err := os.Symlink(filepath.Join(root, "other"), link); err != nil {
		t.Fatal(err)
	}
	res, err := Inspect(context.Background(), Options{Root: root}, []string{filepath.Join(link, "secret")}, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	if _, ok := res.Tree.Lookup(filepath.Join(link, "secret")); ok {
		t.Fatal("inspection descended through a symlink")
	}
	if _, ok := res.Tree.Lookup(filepath.Join(root, "other")); ok {
		t.Fatal("inspection followed the target by another name")
	}
}

func TestInspectMapsASymlinkedRootWithoutChangingItsDisplayPaths(t *testing.T) {
	root := t.TempDir()
	mkfile(t, filepath.Join(root, "chosen", "f"), 512)
	alias := filepath.Join(t.TempDir(), "alias")
	if err := os.Symlink(root, alias); err != nil {
		t.Fatal(err)
	}
	res, err := Inspect(context.Background(), Options{Root: alias}, []string{filepath.Join(alias, "chosen")}, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	if _, ok := res.Tree.Lookup(filepath.Join(alias, "chosen")); !ok || res.Tree.RootPath() != alias {
		t.Fatal("resolved I/O lost the selected display path")
	}
}

func TestInspectKeepsHardlinkCopiesOutsideTheSelectionAlive(t *testing.T) {
	root := t.TempDir()
	original := filepath.Join(root, "chosen", "f")
	mkfile(t, original, 4096)
	if err := os.Link(original, filepath.Join(root, "kept-copy")); err != nil {
		t.Fatal(err)
	}
	res, err := Inspect(context.Background(), Options{Root: root}, []string{filepath.Dir(original)}, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	id, _ := res.Tree.Lookup(filepath.Dir(original))
	if res.Tree.Reclaimable(id) != 0 || res.Files != 1 {
		t.Fatal("unseen hardlink copy was treated as reclaimable")
	}
}

func TestInspectAWholeRootRemainsPrivateAndNormalScansRemainPublishable(t *testing.T) {
	root := t.TempDir()
	mkfile(t, filepath.Join(root, "chosen", "f"), 512)
	partial, err := Inspect(context.Background(), Options{Root: root}, []string{root}, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	if partial.Tree.Node(partial.Tree.Root()).Flags&tree.FlagPartial != 0 {
		t.Fatal("fully listed root was marked incomplete")
	}
	var output bytes.Buffer
	if partial.Tree.Copy().Save(&output) == nil || output.Len() != 0 {
		t.Fatal("copied inspection lost its private context")
	}
	whole, err := Scan(context.Background(), Options{Root: root}, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	if whole.Files != partial.Files || whole.Tree.Save(&output) != nil {
		t.Fatal("ordinary full scan changed")
	}
}

func TestInspectCancellationReleasesItsNativeDirectoryDescriptors(t *testing.T) {
	root := t.TempDir()
	mkfile(t, filepath.Join(root, "chosen", "f"), 512)
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	session, err := start(ctx, Options{Root: root}, []string{filepath.Join(root, "chosen")})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := session.Wait(); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancellation lost: %v", err)
	}
	if session.openFDs.Load() != 0 {
		t.Fatal("inspection retained directory descriptors")
	}
}

func TestInspectKeepsCloudMountAndDatalessEvidence(t *testing.T) {
	for _, test := range []struct {
		name         string
		flags, ext   uint32
		mount, child bool
		want         tree.Flag
	}{
		{"cloud ancestor", 0, efIsSyncRoot, false, true, tree.FlagPartial | tree.FlagSyncRoot},
		{"mounted boundary", 0, 0, true, true, tree.FlagMount},
		{"offline selected folder", sfDataless, 0, false, false, tree.FlagPartial},
	} {
		t.Run(test.name, func(t *testing.T) {
			root := t.TempDir()
			selected := filepath.Join(root, "scope")
			if test.child {
				selected = filepath.Join(selected, "child")
			}
			s := newSession(context.Background(), Options{}, tree.New(root), root, root)
			var err error
			s.selection, err = newPathSelection(root, root, []string{selected})
			if err != nil {
				t.Fatal(err)
			}
			s.apply(&batch{dir: s.t.Root(), path: root, names: []byte("scope"), entries: []entry{{nameLen: 5, kind: tree.KindDir, flags: test.flags, ext: test.ext, mount: test.mount}}})
			id, ok := s.t.Lookup(filepath.Join(root, "scope"))
			if !ok || s.t.Node(id).Flags&test.want != test.want {
				t.Fatalf("lost native boundary flags: %+v", s.t.Node(id))
			}
			if (test.mount || test.flags == sfDataless) && s.pending != 0 {
				t.Fatal("unavailable directory was traversed")
			}
		})
	}
}

func TestInspectOwnTrashFallbackDoesNotAddUnselectedUserFolders(t *testing.T) {
	root := t.TempDir()
	trash := filepath.Join(root, ".Trashes")
	user := filepath.Join(trash, strconv.Itoa(os.Getuid()))
	mkfile(t, filepath.Join(user, "selected"), 512)
	for _, chosen := range []string{filepath.Join(trash, "other-user", "selected"), filepath.Join(user, "selected")} {
		s := newSession(context.Background(), Options{}, tree.New(root), root, root)
		var id tree.ID
		s.t.Write(func(w *tree.Writer) { id = w.AddDir(s.t.Root(), []byte(".Trashes"), 0, tree.FlagPartial) })
		var err error
		s.selection, err = newPathSelection(root, root, []string{chosen})
		if err != nil {
			t.Fatal(err)
		}
		s.apply(&batch{dir: id, path: trash, err: fs.ErrPermission})
		uid, exists := s.t.Lookup(user)
		if chosen == filepath.Join(user, "selected") {
			if !exists || s.t.Node(uid).Flags&tree.FlagPartial == 0 {
				t.Fatal("selected own-Trash ancestor lacks its partial boundary")
			}
		} else if exists || s.pending != 0 {
			t.Fatal("own-Trash fallback added an unselected user folder")
		}
	}
}

func TestInspectionKeepsDatalessFileEvidenceInsideSelectedSubtree(t *testing.T) {
	for _, inspection := range []bool{true, false} {
		root := t.TempDir()
		s := newSession(context.Background(), Options{}, tree.New(root), root, root)
		if inspection {
			var err error
			s.selection, err = newPathSelection(root, root, []string{root})
			if err != nil {
				t.Fatal(err)
			}
		}
		s.apply(&batch{dir: s.t.Root(), path: root, names: []byte("offline"), entries: []entry{{nameLen: 7, kind: tree.KindFile, flags: sfDataless, logical: 4096, nlink: 1, ino: 123}}})
		s.t.Finish()
		id, ok := s.t.Lookup(filepath.Join(root, "offline"))
		if inspection {
			if !ok || s.t.Node(id).Flags&tree.FlagPartial == 0 || s.t.Node(s.t.Root()).Flags&tree.FlagPartial == 0 {
				t.Fatal("folding erased offline file evidence in selected subtree")
			}
		} else {
			var output bytes.Buffer
			if s.t.Save(&output) != nil || s.t.Node(s.t.Root()).Flags&tree.FlagPartial != 0 {
				t.Fatal("ordinary scan became an unpublishable inspection")
			}
		}
	}
}

func TestFullWalkReportsOnlyObservedOnlineOnlyEntries(t *testing.T) {
	root := t.TempDir()
	s := newSession(context.Background(), Options{}, tree.New(root), root, root)
	s.apply(&batch{dir: s.t.Root(), path: root, names: []byte("folderremotelocalmount"), entries: []entry{
		{nameLen: 6, kind: tree.KindDir, flags: sfDataless},
		{nameOff: 6, nameLen: 6, kind: tree.KindFile, flags: sfDataless, alloc: 8192, logical: 65536, nlink: 1},
		{nameOff: 12, nameLen: 5, kind: tree.KindFile, alloc: 4096, logical: 4096, nlink: 1},
		{nameOff: 17, nameLen: 5, kind: tree.KindDir, flags: sfDataless, mount: true},
	}})
	if s.pending != 0 {
		t.Fatal("queued contents inside an online-only directory or mount")
	}
	s.t.Finish()
	close(s.done)
	result, err := s.Wait()
	if err != nil || result.OnlineOnlyFolders != 1 || result.OnlineOnlyFiles != 1 {
		t.Fatalf("online-only observation outside its entry boundary: %+v, %v", result, err)
	}
	if node := result.Tree.Node(result.Tree.Root()); node.Alloc != 4096 || node.Files != 2 {
		t.Fatalf("online-only bytes changed the local allocation or file count: %+v", node)
	}
	if id, ok := result.Tree.Lookup(filepath.Join(root, "folder")); !ok || result.Tree.Node(id).Flags&tree.FlagDenied == 0 {
		t.Fatal("skipped online-only folder was recorded as complete")
	}
	if result.Tree.Node(result.Tree.Root()).Flags&tree.FlagDenied == 0 {
		t.Fatal("a folder with an online-only file was recorded as complete")
	}
	var output bytes.Buffer
	if err := result.Tree.Save(&output); err != nil {
		t.Fatalf("online-only evidence made the normal scan unpublishable: %v", err)
	}
}
