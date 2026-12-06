package tree

import (
	"bytes"
	"encoding/binary"
	"io"
	"strconv"
	"testing"
)

func TestLoadFoldedSharedGroups(t *testing.T) {
	tr := New("/fixture")
	const groups = 137
	tr.Write(func(w *Writer) {
		for key := range uint64(groups) {
			w.Link(key, 2, 4096, tr.Root())
			w.Clone(key, 2, 8192, tr.Root())
		}
		w.AddSmall(tr.Root(), 2*groups, groups*12288, groups*12288, groups*12288, 1)
	})
	var saved bytes.Buffer
	if err := tr.Save(&saved); err != nil {
		t.Fatal(err)
	}
	loaded, err := Load(&saved)
	if err != nil {
		t.Fatal(err)
	}
	for key := range uint64(groups) {
		if g := loaded.links[key]; g == nil || *g != *tr.links[key] {
			t.Fatalf("hardlink %d: %v", key, g)
		}
		if g := loaded.clones[key]; g == nil || *g != *tr.clones[key] {
			t.Fatalf("clone %d: %v", key, g)
		}
	}
	if got := loaded.Reclaimable(loaded.Root()); got != 0 {
		t.Fatalf("folded files have unseen copies, reclaimable = %d", got)
	}
}

func TestSharedGroupWireFormat(t *testing.T) {
	tr := New("/fixture")
	tr.Write(func(w *Writer) {
		dir := w.AddDir(tr.Root(), []byte("other"), 0, 0)
		w.Link(0x102030405, 4, 0x123456789, dir)
		w.Link(0x102030405, 4, 0x123456789, tr.Root())
		w.Clone(93, 3, 8192, dir)
	})
	var saved bytes.Buffer
	if err := tr.Save(&saved); err != nil {
		t.Fatal(err)
	}
	// The existing v3 representation writes each field separately.
	var want bytes.Buffer
	for _, field := range []any{
		uint64(1), uint64(0x102030405), uint32(4), uint32(2), uint64(0x123456789), uint32(1), uint32(0),
		uint64(1), uint64(93), uint32(3), uint32(1), uint64(8192), uint32(1), uint32(1),
	} {
		if err := binary.Write(&want, binary.LittleEndian, field); err != nil {
			t.Fatal(err)
		}
	}
	raw := gunzip(t, saved.Bytes())
	if !bytes.HasSuffix(raw, want.Bytes()) {
		t.Fatal("shared records changed v3 field order or width")
	}
	for _, field := range []int{len(raw) - 8, len(raw) - 4} {
		bad := bytes.Clone(raw)
		binary.LittleEndian.PutUint32(bad[field:], 2)
		if _, err := Load(bytes.NewReader(gzipBytes(bad))); err == nil {
			t.Fatal("accepted a shared group referring to an absent node")
		}
	}
	badCount := bytes.Clone(raw)
	binary.LittleEndian.PutUint64(badCount[len(raw)-want.Len():], 129)
	if _, err := Load(bytes.NewReader(gzipBytes(badCount))); err == nil || err.Error() != "corrupt tree file: shared groups" {
		t.Fatalf("impossible group count in two nodes with no folded files: %v", err)
	}
	// Keep the gzip checksum valid so the decoder must reject the broken record itself.
	for _, cut := range []int{1, 4, 31} {
		if _, err := Load(bytes.NewReader(gzipBytes(raw[:len(raw)-cut]))); err == nil {
			t.Fatalf("accepted a record shortened by %d bytes", cut)
		}
	}
}

func BenchmarkPersistSharedGroups(b *testing.B) {
	tr := New("/fixture")
	tr.Write(func(w *Writer) {
		for i := range 2048 {
			dir := w.AddDir(tr.Root(), []byte(strconv.Itoa(i)), 1, 0)
			for j := range 32 {
				key := uint64(i*32 + j)
				w.Link(key, 2, 4096, dir)
				w.Clone(key, 2, 4096, dir)
			}
			w.AddSmall(dir, 64, 64*4096, 64*4096, 64*4096, 1)
		}
	})
	var saved bytes.Buffer
	if err := tr.Save(&saved); err != nil {
		b.Fatal(err)
	}
	b.Run("save", func(b *testing.B) {
		b.ReportAllocs()
		for b.Loop() {
			if err := tr.Save(io.Discard); err != nil {
				b.Fatal(err)
			}
		}
	})
	b.Run("load", func(b *testing.B) {
		b.ReportAllocs()
		for b.Loop() {
			loaded, err := Load(bytes.NewReader(saved.Bytes()))
			if err != nil || len(loaded.links) != len(tr.links) || len(loaded.clones) != len(tr.clones) {
				b.Fatalf("group round trip failed: %v", err)
			}
		}
	})
}
