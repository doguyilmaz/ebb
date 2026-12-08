package walk

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"strconv"
	"sync"
	"testing"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestInspectionPolicyDoesNotReadExcludedSubtrees(t *testing.T) {
	for _, reader := range []string{"", "generic"} {
		t.Run("reader="+reader, func(t *testing.T) {
			root := t.TempDir()
			// Use one spelling per physical directory: default APFS treats
			// Library and LIBRARY as the same entry.
			folders := []string{"LIBRARY", "Tool.APP", ".cache", "node_modules"}
			for _, folder := range append(folders, "Documents") {
				mkfile(t, filepath.Join(root, folder, "inner", "file"), 4096)
			}
			policy := InspectionPolicy{SkipNames: []string{"Library", "node_modules"}, SkipExtensions: []string{".app"}, SkipHiddenDirectories: true, MaxEntries: 20, MaxNameBytes: 4096}
			res, err := InspectWithPolicy(context.Background(), Options{Root: root, Reader: reader, SmallThreshold: 1}, []string{root}, policy, 0, nil)
			if err != nil {
				t.Fatal(err)
			}
			if res.Dirs != 3 || res.Files != 1 || len(res.Problems) != 0 {
				t.Fatalf("unexpected inventory: %+v", res)
			}
			for _, folder := range folders {
				path := filepath.Join(root, folder)
				id, ok := res.Tree.Lookup(path)
				if !ok || res.Tree.Node(id).Flags&tree.FlagPartial == 0 {
					t.Fatalf("missing incomplete boundary: %s", folder)
				}
				if _, ok := res.Tree.Lookup(filepath.Join(path, "inner")); ok {
					t.Fatalf("excluded subtree was visited: %s", folder)
				}
			}
			var data bytes.Buffer
			if res.Tree.Save(&data) == nil || data.Len() != 0 {
				t.Fatal("private filtered tree became a disk snapshot")
			}
			if _, err := Update(context.Background(), res.Tree, []string{root}, nil, Options{}); err == nil {
				t.Fatal("filtered tree accepted incremental update")
			}
			whole, err := Scan(context.Background(), Options{Root: root, Reader: reader, SmallThreshold: 1}, 0, nil)
			if err != nil || whole.Files != 5 || whole.Tree.Save(&data) != nil {
				t.Fatalf("normal scan changed: %v", err)
			}
		})
	}
}

func TestInspectionLimitsRejectPartialResultsAndReleaseDescriptors(t *testing.T) {
	for _, reader := range []string{"", "generic"} {
		for _, names := range []bool{false, true} {
			t.Run("reader="+reader+"/names="+strconv.FormatBool(names), func(t *testing.T) {
				root := t.TempDir()
				for n := range 20 {
					mkfile(t, filepath.Join(root, "folder", "entry-"+strconv.Itoa(n)), 1)
				}
				policy := InspectionPolicy{MaxEntries: 3, MaxNameBytes: 4096}
				if names {
					policy.MaxEntries, policy.MaxNameBytes = 100, 1
				}
				res, err := InspectWithPolicy(context.Background(), Options{Root: root, Reader: reader}, []string{root}, policy, 0, nil)
				if !errors.Is(err, ErrInspectionLimit) || res != nil {
					t.Fatalf("limit became partial success: %+v, %v", res, err)
				}
				ctx, cancel := context.WithCancelCause(context.Background())
				defer cancel(nil)
				budget := &inspectionBudget{maxEntries: policy.MaxEntries, maxNames: policy.MaxNameBytes, cancel: cancel}
				session, err := start(ctx, Options{Root: root, Reader: reader, inspectionPolicy: &policy, inspectionBudget: budget}, []string{root})
				if err != nil {
					t.Fatal(err)
				}
				_, _ = session.Wait()
				if !errors.Is(context.Cause(ctx), ErrInspectionLimit) || session.openFDs.Load() != 0 || session.pending != 0 {
					t.Fatalf("unfinished bounded scan: cause=%v, descriptors=%d, pending=%d", context.Cause(ctx), session.openFDs.Load(), session.pending)
				}
			})
		}
	}
}

func TestInspectionPolicyCancellationAndRequiredLimits(t *testing.T) {
	root := t.TempDir()
	for _, policy := range []InspectionPolicy{{}, {MaxEntries: 10}, {MaxNameBytes: 10}} {
		if res, err := InspectWithPolicy(context.Background(), Options{Root: root}, []string{root}, policy, 0, nil); err == nil || res != nil {
			t.Fatal("unbounded inventory admitted")
		}
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if res, err := InspectWithPolicy(ctx, Options{Root: root}, []string{root}, InspectionPolicy{MaxEntries: 10, MaxNameBytes: 100}, 0, nil); !errors.Is(err, context.Canceled) || res != nil {
		t.Fatalf("cancelled inventory: %+v, %v", res, err)
	}
}

func TestInspectionPolicySkipsSyncedDirectoryBeforeQueueingIt(t *testing.T) {
	root := t.TempDir()
	s := newSession(context.Background(), Options{inspectionPolicy: &InspectionPolicy{SkipSyncedDirectories: true}}, tree.New(root), root, root)
	s.selection, _ = newPathSelection(root, root, []string{root})
	s.apply(&batch{dir: s.t.Root(), path: root, names: []byte("Synced"), entries: []entry{{nameLen: 6, kind: tree.KindDir, ext: efIsSyncRoot}}})
	id, ok := s.t.Lookup(filepath.Join(root, "Synced"))
	if !ok || s.t.Node(id).Flags&(tree.FlagSyncRoot|tree.FlagPartial) != tree.FlagSyncRoot|tree.FlagPartial || s.pending != 0 {
		t.Fatal("synced directory lost its boundary or was traversed")
	}
}

func TestInspectionReservationsStayWithinLimitsAcrossWorkers(t *testing.T) {
	ctx, cancel := context.WithCancelCause(context.Background())
	defer cancel(nil)
	budget := &inspectionBudget{maxEntries: 37, maxNames: 80, cancel: cancel}
	var wg sync.WaitGroup
	for range 100 {
		wg.Go(func() { _ = budget.reserve(1, 3) })
	}
	wg.Wait()
	if budget.entries.Load() > budget.maxEntries || budget.names.Load() > budget.maxNames || !errors.Is(context.Cause(ctx), ErrInspectionLimit) {
		t.Fatal("concurrent reservations exceeded storage bounds")
	}
}

func BenchmarkInspectionPolicy(b *testing.B) {
	root := b.TempDir()
	for dir := range 40 {
		folder := filepath.Join(root, "folder-"+strconv.Itoa(dir))
		if err := os.Mkdir(folder, 0700); err != nil {
			b.Fatal(err)
		}
		for file := range 50 {
			if err := os.WriteFile(filepath.Join(folder, "file-"+strconv.Itoa(file)), []byte("owned benchmark data"), 0600); err != nil {
				b.Fatal(err)
			}
		}
	}
	for _, name := range []string{"scan", "bounded"} {
		b.Run(name, func(b *testing.B) {
			b.ReportAllocs()
			for b.Loop() {
				options := Options{Root: root, Threads: 4}
				var result *Result
				var err error
				if name == "scan" {
					result, err = Scan(context.Background(), options, 0, nil)
				} else {
					result, err = InspectWithPolicy(context.Background(), options, []string{root}, InspectionPolicy{MaxEntries: 10_000, MaxNameBytes: 1 << 20}, 0, nil)
				}
				if err != nil || result.Files != 2000 {
					b.Fatalf("metadata inventory: %+v, %v", result, err)
				}
				b.ReportMetric(float64(result.Files), "files")
			}
		})
	}
}

func TestInspectionIndividualFilesRetainsZeroAllocationWithoutChangingDefaultScans(t *testing.T) {
	for _, reader := range []string{"", "generic"} {
		t.Run("reader="+reader, func(t *testing.T) {
			root := t.TempDir()
			small := filepath.Join(root, "small.png")
			if err := os.WriteFile(small, []byte{1}, 0600); err != nil {
				t.Fatal(err)
			}
			empty := filepath.Join(root, "empty.png")
			if err := os.WriteFile(empty, nil, 0600); err != nil {
				t.Fatal(err)
			}
			sparse := filepath.Join(root, "sparse.png")
			file, err := os.Create(sparse)
			if err != nil {
				t.Fatal(err)
			}
			err = file.Truncate(1024)
			closeErr := file.Close()
			if err != nil || closeErr != nil {
				t.Fatal(err, closeErr)
			}
			policy := InspectionPolicy{RetainIndividualFiles: true, MaxEntries: 10, MaxNameBytes: 4096}
			result, err := InspectWithPolicy(context.Background(), Options{Root: root, Reader: reader}, []string{root}, policy, 0, nil)
			if err != nil {
				t.Fatal(err)
			}
			for _, path := range []string{small, empty, sparse} {
				if id, found := result.Tree.Lookup(path); !found || result.Tree.Node(id).Kind != tree.KindFile {
					t.Fatalf("individual file lost: %s", path)
				}
			}
			if result.Tree.Node(result.Tree.Root()).SmallCount != 0 {
				t.Fatal("individual files were also folded")
			}
			policy.MaxEntries = 2
			if result, err := InspectWithPolicy(context.Background(), Options{Root: root, Reader: reader}, []string{root}, policy, 0, nil); result != nil || !errors.Is(err, ErrInspectionLimit) {
				t.Fatalf("retention bypassed budget: %v", err)
			}
			normal, err := Scan(context.Background(), Options{Root: root, Reader: reader}, 0, nil)
			if err != nil {
				t.Fatal(err)
			}
			for _, path := range []string{small, empty, sparse} {
				if _, found := normal.Tree.Lookup(path); found {
					t.Fatalf("default scan unexpectedly retained %s", path)
				}
			}
		})
	}
}
