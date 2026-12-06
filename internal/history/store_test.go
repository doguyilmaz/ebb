package history

import (
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func snap(at time.Time, dirs ...Dir) *Snapshot {
	return &Snapshot{Meta: Meta{Time: at, Root: "/r", Used: 100}, Dirs: dirs}
}

func TestSaveListLoad(t *testing.T) {
	s := Open(t.TempDir())
	t1 := time.Date(2026, 10, 10, 9, 0, 0, 0, time.UTC)
	if err := s.Save(snap(t1, Dir{Path: "/r/a", Alloc: 5})); err != nil {
		t.Fatal(err)
	}
	observed := snap(t1.Add(time.Hour), Dir{Path: "/r/a", Alloc: 7})
	observed.Meta.OnlineOnly = &ScanOnlineOnly{Files: 2, Folders: 1}
	observed.Meta.ReadCoverage = &ScanReadCoverage{Skipped: 3, Earlier: true}
	if err := s.Save(observed); err != nil {
		t.Fatal(err)
	}
	metas, err := s.List()
	if err != nil || len(metas) != 2 || !metas[0].Time.After(metas[1].Time) {
		t.Fatalf("list %+v %v", metas, err)
	}
	if metas[0].ID != "20261010T100000Z" {
		t.Fatalf("id %q", metas[0].ID)
	}
	if metas[0].OnlineOnly == nil || *metas[0].OnlineOnly != *observed.Meta.OnlineOnly || metas[1].OnlineOnly != nil {
		t.Fatalf("history changed the observation or invented one for an earlier scan: %+v", metas)
	}
	if metas[0].ReadCoverage == nil || *metas[0].ReadCoverage != *observed.Meta.ReadCoverage || metas[1].ReadCoverage != nil {
		t.Fatalf("history did not preserve scoped read coverage: %+v", metas)
	}
	latest, err := s.Load(metas[0].ID)
	if err != nil || latest.Meta.OnlineOnly == nil || *latest.Meta.OnlineOnly != *observed.Meta.OnlineOnly {
		t.Fatalf("saved scan lost online-only evidence: %+v %v", latest, err)
	}
	if latest.Meta.ReadCoverage == nil || *latest.Meta.ReadCoverage != *observed.Meta.ReadCoverage {
		t.Fatalf("saved scan lost its read coverage: %+v", latest.Meta.ReadCoverage)
	}
	got, err := s.Load(metas[1].ID)
	if err != nil || len(got.Dirs) != 1 || got.Dirs[0].Alloc != 5 {
		t.Fatalf("load %+v %v", got, err)
	}
	prev, err := s.Previous(Meta{Root: "/r", Time: t1.Add(30 * time.Minute)})
	if err != nil || prev.Meta.ID != metas[1].ID {
		t.Fatalf("previous %+v %v", prev, err)
	}
	if _, err := s.Previous(Meta{Root: "/other", Time: t1.Add(2 * time.Hour)}); err == nil {
		t.Fatal("other roots never count as previous")
	}
}

func TestSameSecondDoesNotOverwrite(t *testing.T) {
	s := Open(t.TempDir())
	at := time.Date(2026, 10, 10, 9, 0, 0, 0, time.UTC)
	s.Save(snap(at))
	s.Save(snap(at.Add(100 * time.Millisecond)))
	if metas, _ := s.List(); len(metas) != 2 || metas[0].ID == metas[1].ID {
		t.Fatalf("%+v", metas)
	}
}

func TestLoadRejectsCorruptSnapshot(t *testing.T) {
	s := Open(t.TempDir())
	at := time.Date(2026, 10, 10, 9, 0, 0, 0, time.UTC)
	if err := s.Save(snap(at, Dir{Path: "/r/a", Alloc: 5})); err != nil {
		t.Fatal(err)
	}
	metas, err := s.List()
	if err != nil || len(metas) != 1 {
		t.Fatalf("list: %v %+v", err, metas)
	}
	p := filepath.Join(s.dir, metas[0].ID+".snap")
	b, err := os.ReadFile(p)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(p, b[:len(b)/2], 0o600); err != nil {
		t.Fatal(err)
	}
	if _, err := s.Load(metas[0].ID); err == nil {
		t.Fatal("a truncated snapshot must fail to load")
	}
}

func TestRetentionKeepsWeekly(t *testing.T) {
	s := Open(t.TempDir())
	start := time.Date(2026, 3, 2, 12, 0, 0, 0, time.UTC)
	var times []time.Time
	for i := range 100 {
		at := start.Add(time.Duration(i) * 48 * time.Hour)
		times = append(times, at)
		if err := s.Save(snap(at)); err != nil {
			t.Fatal(err)
		}
	}
	metas, _ := s.List()
	for _, at := range times[40:] {
		if !slices.ContainsFunc(metas, func(m Meta) bool { return m.Time.Equal(at) }) {
			t.Fatalf("newest 60 must all be kept; %v missing", at)
		}
	}
	weeks := map[string]int{}
	for _, m := range metas[60:] {
		y, w := m.Time.ISOWeek()
		weeks[fmt.Sprint(y, w)]++
	}
	for wk, n := range weeks {
		if n != 1 {
			t.Fatalf("week %s kept %d snapshots", wk, n)
		}
	}
	if len(metas) <= 60 || len(metas) >= 100 {
		t.Fatalf("kept %d", len(metas))
	}
}

func TestDiffAndExplaining(t *testing.T) {
	a := snap(time.Now(), Dir{Path: "/r/a", Alloc: 10 << 30}, Dir{Path: "/r/a/b", Alloc: 2 << 30}, Dir{Path: "/r/c", Alloc: 5 << 30})
	b := snap(time.Now(), Dir{Path: "/r/a", Alloc: 20 << 30}, Dir{Path: "/r/a/b", Alloc: 11 << 30}, Dir{Path: "/r/new", Alloc: 3 << 30})
	changes := Diff(a, b, 1<<30)
	if len(changes) != 4 || changes[0].Path != "/r/a" || changes[0].Delta != 10<<30 {
		t.Fatalf("diff %+v", changes)
	}
	exp := Explaining(changes)
	var got []string
	for _, c := range exp {
		got = append(got, c.Path)
	}
	slices.Sort(got)
	if !slices.Equal(got, []string{"/r/a/b", "/r/c", "/r/new"}) {
		t.Fatalf("explaining %v", got)
	}
}

func TestFromTree(t *testing.T) {
	tr := tree.New("/r")
	tr.Write(func(w *tree.Writer) {
		a := w.AddDir(tr.Root(), []byte("a"), 1, 0)
		w.AddFile(a, []byte("f"), tree.KindFile, 10<<20, 5<<20, 12<<20, 5, 0)
		s := w.AddDir(tr.Root(), []byte("small"), 1, 0)
		w.AddSmall(s, 1, 1000, 1000, 1000, 1)
		removed := w.AddDir(tr.Root(), []byte("removed"), 1, 0)
		w.AddFile(removed, []byte("f"), tree.KindFile, 10<<20, 10<<20, 10<<20, 3, 0)
		w.Remove(removed)
	})
	dirs := FromTree(tr, 10<<20, func(p string) string {
		if p == "/r/a" {
			return "/display-a"
		}
		return "/source" + p
	})
	want := []Dir{
		{Path: "/display-a", Alloc: 10 << 20, Unique: 5 << 20, Files: 1, MaxMtime: 5},
		{Path: "/source/r", Alloc: (10 << 20) + 1000, Unique: (5 << 20) + 1000, Files: 2, MaxMtime: 5},
	}
	if !slices.Equal(dirs, want) {
		t.Fatalf("directories %+v, want %+v", dirs, want)
	}
}

func BenchmarkFromTree(b *testing.B) {
	for _, size := range []struct {
		name  string
		bytes uint64
	}{
		{"mostly-small-folders", 4 << 10},
		{"large-folders", 16 << 20},
	} {
		b.Run(size.name, func(b *testing.B) {
			tr := tree.New("/private/var/fixtures/Workspace")
			tr.Write(func(w *tree.Writer) {
				for i := range 1000 {
					top := w.AddDir(tr.Root(), fmt.Appendf(nil, "Project %04d", i), 1, 0)
					for j := range 100 {
						dir := w.AddDir(top, fmt.Appendf(nil, "Workstream %03d", j), 1, 0)
						w.AddFile(dir, []byte("Item.dat"), tree.KindFile, size.bytes, size.bytes, size.bytes, 2, 0)
					}
				}
			})
			tr.Finish()
			want := 1
			if size.bytes >= 10<<20 {
				want = 101001
			}
			display := func(path string) string { return path }
			b.ReportAllocs()
			for b.Loop() {
				if dirs := FromTree(tr, 10<<20, display); len(dirs) != want {
					b.Fatalf("snapshot has %d folders, want %d", len(dirs), want)
				}
			}
		})
	}
}
