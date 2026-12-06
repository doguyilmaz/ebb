package sources

import (
	"fmt"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
)

func assertConserved(t *testing.T, flows Flows, total uint64) {
	t.Helper()
	if flows.Total != total {
		t.Errorf("mapped bytes = %d, want %d", flows.Total, total)
	}
	for column := 0; column < 3; column++ {
		var sum uint64
		for _, node := range flows.Nodes {
			if node.Column == column {
				sum += node.Bytes
			}
		}
		if sum != total {
			t.Errorf("column %d total=%d want=%d", column, sum, total)
		}
	}
	for _, node := range flows.Nodes {
		var incoming, outgoing uint64
		for _, link := range flows.Links {
			if link.To == node.ID {
				incoming += link.Bytes
			}
			if link.From == node.ID {
				outgoing += link.Bytes
			}
		}
		if node.Column > 0 && incoming != node.Bytes {
			t.Errorf("%s incoming=%d node=%d", node.ID, incoming, node.Bytes)
		}
		if node.Column < 2 && outgoing != node.Bytes {
			t.Errorf("%s outgoing=%d node=%d", node.ID, outgoing, node.Bytes)
		}
	}
}

func TestFlowsIncludeFilesDirectlyInTheScannedRoot(t *testing.T) {
	tr := build(t, "/h", map[string]uint64{"Documents/inside": 10})
	tr.Write(func(w *tree.Writer) {
		w.AddFile(tr.Root(), []byte("archive.data"), tree.KindFile, 30<<20, 30<<20, 30<<20, 1, 0)
	})
	tr.Finish()
	flows := Build(tr, volume.Firmlinks{}, "/h", nil)
	assertConserved(t, flows, tr.Reclaimable(tr.Root()))
	var summary bool
	for _, node := range flows.Nodes {
		if node.Column == 0 && node.Path == "/h" {
			summary = true
		}
	}
	if !summary {
		t.Error("root files need a browseable summary")
	}
}

func TestFlowsWithNoSubfoldersStillMapTheScannedFiles(t *testing.T) {
	tr := build(t, "/h", map[string]uint64{})
	tr.Write(func(w *tree.Writer) {
		w.AddFile(tr.Root(), []byte("archive.data"), tree.KindFile, 30<<20, 30<<20, 30<<20, 1, 0)
	})
	tr.Finish()
	assertConserved(t, Build(tr, volume.Firmlinks{}, "/h", nil), tr.Reclaimable(tr.Root()))
}

func TestFlowsKeepSmallerLocationsAndTheirOwnersInASummary(t *testing.T) {
	files := map[string]uint64{}
	for index := 0; index < 15; index++ {
		files[fmt.Sprintf("folder-%02d/file", index)] = uint64(100 - index)
	}
	tr := build(t, "/h", files)
	findings := []finding.Finding{{ID: "small", Owner: "Smaller tool", Category: "app-cache", Safety: finding.Regenerable, Actions: []finding.Action{{Kind: "trash"}}, Targets: []finding.Target{{Path: "/h/folder-14", Bytes: 86 << 20}}}}
	flows := Build(tr, volume.Firmlinks{}, "/h", findings)
	assertConserved(t, flows, tr.Reclaimable(tr.Root()))
	var places int
	var attributed bool
	for _, node := range flows.Nodes {
		if node.Column == 0 {
			places++
		}
		if node.ID == "o:Smaller tool" && node.Bytes == 86<<20 {
			attributed = true
		}
	}
	if places != 13 {
		t.Errorf("largest twelve plus one summary: %d", places)
	}
	if !attributed {
		t.Error("summary lost the smaller folder's known owner")
	}
}

func TestFlowsCountSharedClonesOnceAndPreserveTheReclaimableBasis(t *testing.T) {
	tr := tree.New("/h")
	tr.Write(func(w *tree.Writer) {
		a := w.AddDir(tr.Root(), []byte("a"), 1, 0)
		b := w.AddDir(tr.Root(), []byte("b"), 1, 0)
		w.Clone(77, 2, 8<<20, a)
		w.AddFile(a, []byte("original"), tree.KindFile, 8<<20, 8<<20, 8<<20, 1, tree.FlagClone)
		w.Clone(77, 2, 8<<20, b)
		w.AddFile(b, []byte("copy"), tree.KindFile, 8<<20, 0, 8<<20, 1, tree.FlagClone)
	})
	tr.Finish()
	assertConserved(t, Build(tr, volume.Firmlinks{}, "/h", nil), 8<<20)
}

func TestFlowsDoNotClaimAParentTargetAgainInTheRemainder(t *testing.T) {
	tr := build(t, "/h", map[string]uint64{"project/file": 10})
	tr.Write(func(w *tree.Writer) { w.AddFile(tr.Root(), []byte("loose"), tree.KindFile, 5<<20, 5<<20, 5<<20, 1, 0) })
	tr.Finish()
	findings := []finding.Finding{{ID: "parent", Owner: "Parent tool", Category: "app-cache", Safety: finding.Regenerable, Actions: []finding.Action{{Kind: "trash"}}, Targets: []finding.Target{{Path: "/h", Bytes: 15 << 20}}}}
	flows := Build(tr, volume.Firmlinks{}, "/h", findings)
	assertConserved(t, flows, 15<<20)
	for _, node := range flows.Nodes {
		if node.ID == "o:Parent tool" {
			t.Error("Cannot attribute an overlapping parent target to the summary without evidence for its unshown part")
		}
	}
}

func TestFlowsKeepDataHeldOutsideTheScanExcluded(t *testing.T) {
	tr := tree.New("/h")
	tr.Write(func(w *tree.Writer) {
		folder := w.AddDir(tr.Root(), []byte("linked"), 1, 0)
		w.Link(17, 3, 8<<20, folder)
		w.AddFile(folder, []byte("file"), tree.KindFile, 8<<20, 8<<20, 8<<20, 1, 0)
	})
	tr.Finish()
	flows := Build(tr, volume.Firmlinks{}, "/h", nil)
	assertConserved(t, flows, 0)
	if len(flows.Nodes) != 0 || len(flows.Links) != 0 {
		t.Fatal("No invented reclaimable flow for bytes kept outside the scan")
	}
}
