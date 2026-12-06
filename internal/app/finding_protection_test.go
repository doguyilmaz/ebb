package app

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestCleanupFindingsShowProtectedLocationsAndReadyEstimate(t *testing.T) {
	home, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	root := filepath.Join(home, "Work", "Projects")
	env := &sys.Fake{HomeDir: home, GOOS: "darwin", Time: time.Now(), Envs: map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"}}
	a, err := New(env)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { <-a.BeginShutdown() })

	const block = 2 << 20
	target := func(relative string) finding.Target {
		path := filepath.Join(root, relative)
		if err := os.MkdirAll(path, 0o700); err != nil {
			t.Fatal(err)
		}
		write(t, filepath.Join(path, "fixture.bin"), block)
		return finding.Target{Path: path, Bytes: block, Alloc: block}
	}
	kept, sibling, synced := target("Studio [A]"), target("Studio A"), target("Delivery/Sync")
	local := target("Delivery/Sync Local")
	container := finding.Target{Path: filepath.Dir(synced.Path), Bytes: block, Alloc: block}
	tr := tree.New(a.Links.Real(root))
	tr.Write(func(w *tree.Writer) {
		for _, name := range []string{"Studio [A]", "Studio A"} {
			dir := w.AddDir(tr.Root(), []byte(name), 0, 0)
			w.AddFile(dir, []byte("fixture.bin"), tree.KindFile, block, block, block, 1, 0)
		}
		parent := w.AddDir(tr.Root(), []byte("Delivery"), 0, 0)
		child := w.AddDir(parent, []byte("Sync"), 0, tree.FlagSyncRoot)
		w.AddFile(child, []byte("fixture.bin"), tree.KindFile, block, block, block, 1, 0)
		neighbor := w.AddDir(parent, []byte("Sync Local"), 0, 0)
		w.AddFile(neighbor, []byte("fixture.bin"), tree.KindFile, block, block, block, 1, 0)
	})
	tr.Finish()
	makeFinding := func(id string, targets ...finding.Target) finding.Finding {
		f := finding.Finding{ID: id, RuleID: id, Title: id, Category: "app-cache", Safety: finding.Regenerable, Targets: targets, Actions: []finding.Action{{Kind: "trash"}}}
		f.Total()
		return f
	}
	mixed := makeFinding("mixed", kept, sibling, local)
	cloud := makeFinding("cloud", synced, container)
	trash := makeFinding("trash", kept)
	trash.Actions[0].Kind = "empty-trash"
	result := &ScanResult{Tree: tr, Findings: []finding.Finding{mixed, cloud, trash}}
	result.Meta.ID, result.Meta.Time = "cleanup-protection", env.Now()
	if _, err := a.saveLast(result); err != nil {
		t.Fatal(err)
	}
	before := a.Settings()
	after := before
	after.Protect = []string{`~/Work/Projects/Studio \[A\]/**`}
	if _, err := a.SaveSettingsIfCurrent(before, after); err != nil {
		t.Fatal(err)
	}
	response, err := a.Findings("", 0, false)
	if err != nil || len(response.Findings) != 3 || response.Reclaimable != 3*block {
		t.Fatalf("findings: %+v, %v", response, err)
	}
	m, c, special := response.Findings[0], response.Findings[1], response.Findings[2]
	if m.Protection == nil || m.Protection.KeptLocations != 1 || m.Protection.ReviewBytes != 2*block || m.Bytes != 3*block ||
		m.Targets[0].Protection != "rule" || m.Targets[1].Protection != "" || m.Targets[2].Protection != "" {
		t.Fatalf("mixed finding: %+v", m)
	}
	if c.Protection == nil || c.Protection.ReviewBytes != 0 || c.Protection.KeptLocations != 2 ||
		c.Targets[0].Protection != "cloud" || c.Targets[1].Protection != "contains-cloud" {
		t.Fatalf("synced finding: %+v", c)
	}
	if special.Protection != nil || special.Targets[0].Protection != "" {
		t.Fatalf("Empty Trash must keep its per-child guard: %+v", special)
	}
	explanation, err := a.Explain(kept.Path)
	if err != nil || len(explanation.Findings) < 1 || explanation.Findings[0].Targets[0].Protection != "rule" {
		t.Fatalf("explanation: %+v, %v", explanation, err)
	}
	plan, err := a.Plan(clean.Request{FindingIDs: []string{"mixed"}, Source: "ui"})
	if err != nil || len(plan.Items) != 3 || plan.Bytes != 2*block {
		t.Fatalf("plan: %+v, %v", plan, err)
	}
	for _, item := range plan.Items {
		if item.Path == kept.Path && !strings.Contains(item.Blocked, "on your protect list") || item.Path != kept.Path && item.Blocked != "" {
			t.Fatalf("review diverged from list: %+v", item)
		}
	}
	if _, err := a.SaveSettingsIfCurrent(after, before); err != nil {
		t.Fatal(err)
	}
	response, err = a.Findings("", 0, false)
	if err != nil || len(response.Findings) != 3 || response.Findings[0].Protection != nil || response.Findings[0].Targets[0].Protection != "" {
		t.Fatalf("the read projection must not edit the saved scan: %+v, %v", response, err)
	}
}
