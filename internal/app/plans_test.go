package app

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
)

const testRules = `
[[rule]]
id = "test.cache"
title = "Test cache"
category = "package-cache"
paths = ["~/w/cache"]
safety = "regenerable"
why = "w"
impact = "i"
min_size = "1MB"
min_target = "1MB"
action = { kind = "delete" }

[[rule]]
id = "test.dl"
title = "Test downloads"
category = "installer"
paths = ["~/w/old.dmg"]
safety = "caution"
why = "w"
impact = "i"
min_size = "1MB"
min_target = "1MB"
action = { kind = "trash" }
`

func cleanApp(t *testing.T) (*App, string) {
	t.Helper()
	home := t.TempDir()
	os.MkdirAll(filepath.Join(home, ".config", "ebb", "rules"), 0o755)
	os.WriteFile(filepath.Join(home, ".config", "ebb", "rules", "t.toml"), []byte(testRules), 0o600)
	env := &sys.Fake{HomeDir: home, GOOS: "darwin", Time: time.Now(),
		Envs:  map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"},
		RunFn: func(string, string, ...string) ([]byte, error) { return nil, sys.ErrSandbox }}
	a, err := New(env)
	if err != nil {
		t.Fatal(err)
	}
	write(t, filepath.Join(home, "w", "cache", "blob"), 3<<20)
	write(t, filepath.Join(home, "w", "old.dmg"), 2<<20)
	if _, err := a.Scan(context.Background(), ScanOptions{Root: home}, nil); err != nil {
		t.Fatal(err)
	}
	return a, home
}

func TestPlanExecuteUpdatesTreeAndFindings(t *testing.T) {
	a, home := cleanApp(t)
	p, err := a.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "cli"})
	if err != nil || p.NeedsApproval {
		t.Fatalf("%+v %v", p, err)
	}
	res, err := a.Execute(context.Background(), p.ID, nil)
	if err != nil || res.Done != 1 {
		t.Fatalf("%+v %v", res, err)
	}
	last, _ := a.Last()
	if _, ok := lookupScannedFixture(t, a, last, filepath.Join(home, "w", "cache")); ok {
		t.Fatal("deleted folder still in the tree")
	}
	for _, f := range last.Findings {
		if f.ID == "test.cache" {
			t.Fatal("finding for deleted folder still listed")
		}
	}
	fresh, _ := New(a.Env)
	if r, _ := fresh.Last(); r == nil || len(r.Findings) != len(last.Findings) {
		t.Fatal("the updated scan must be saved")
	}
}

func TestExecuteNeedsApprovalForCaution(t *testing.T) {
	a, _ := cleanApp(t)
	p, _ := a.Plan(clean.Request{FindingIDs: []string{"test.dl"}})
	if _, err := a.Execute(context.Background(), p.ID, nil); !errors.Is(err, clean.ErrNeedsApproval) {
		t.Fatalf("%v", err)
	}
	if _, err := a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	res, err := a.Execute(context.Background(), p.ID, nil)
	if err != nil || res.Done != 1 {
		t.Fatalf("%+v %v", res, err)
	}
	if _, err := a.Execute(context.Background(), p.ID, nil); err == nil {
		t.Fatal("a plan runs once")
	}
	ops, _ := a.Ops(10)
	if err := a.Undo(ops[0].ID); err != nil {
		t.Fatal(err)
	}
}

func TestEmptyTrashRefreshesRecordedContentsAfterRefusalAndSuccess(t *testing.T) {
	a, home := cleanApp(t)
	ctx := context.Background()
	trash := filepath.Join(home, ".Trash")
	original := filepath.Join(trash, "folder", "original.bin")
	added := filepath.Join(trash, "folder", "added.bin")
	write(t, original, 12<<20)
	before, err := a.Scan(ctx, ScanOptions{Root: home, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	request := clean.Request{FindingIDs: []string{"trash"}, FindingScanID: before.Meta.ID}
	run := func(mutate func()) clean.Result {
		t.Helper()
		p, err := a.Plan(request)
		if err != nil || len(p.Items) != 1 || p.Items[0].Blocked != "" {
			t.Fatalf("unexpected Trash plan: %+v, %v", p, err)
		}
		if mutate != nil {
			mutate()
		}
		if _, err := a.Approve(p.ID); err != nil {
			t.Fatal(err)
		}
		res, err := a.Execute(ctx, p.ID, nil)
		if err != nil {
			t.Fatal(err)
		}
		return res
	}
	refused := run(func() { write(t, added, 3<<20) })
	if refused.Refused != 1 || refused.Done != 0 {
		t.Fatalf("changed Trash review should be refused: %+v", refused)
	}
	current, err := a.Last()
	if err != nil {
		t.Fatal(err)
	}
	for _, file := range []string{original, added} {
		if _, ok := lookupScannedFixture(t, a, current, file); !ok {
			t.Fatalf("current scan does not show kept item %q", file)
		}
		if _, err := os.Stat(file); err != nil {
			t.Fatalf("kept item is missing: %v", err)
		}
	}
	updated := false
	for _, f := range current.Findings {
		if f.ID == "trash" {
			id, ok := lookupScannedFixture(t, a, current, trash)
			updated = ok && f.Bytes == current.Tree.Reclaimable(id) && f.Bytes >= 15<<20
		}
	}
	if !updated {
		t.Fatal("Trash finding does not reflect the remaining contents")
	}
	request.FindingScanID = current.Meta.ID
	if completed := run(nil); completed.Done != 1 {
		t.Fatalf("fresh review could not empty Trash: %+v", completed)
	}
	current, err = a.Last()
	if err != nil {
		t.Fatal(err)
	}
	if _, ok := lookupScannedFixture(t, a, current, original); ok {
		t.Fatal("the refreshed scan still shows emptied contents")
	}
	for _, f := range current.Findings {
		if f.ID == "trash" {
			t.Fatal("the refreshed scan still suggests emptying an empty Trash")
		}
	}
}

// The window and `ebb approve` can both say yes to a plan an agent made, and
// the agent can run it meanwhile.
func TestApproveWhileThePlanRuns(t *testing.T) {
	a, _ := cleanApp(t)
	p, err := a.Plan(clean.Request{FindingIDs: []string{"test.dl"}})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	stop := make(chan struct{})
	var wg sync.WaitGroup
	wg.Go(func() {
		for {
			select {
			case <-stop:
				return
			default:
				a.Approve(p.ID)
			}
		}
	})
	res, err := a.Execute(context.Background(), p.ID, nil)
	close(stop)
	wg.Wait()
	if err != nil || res.Done != 1 {
		t.Fatalf("%+v %v", res, err)
	}
}

// `ebb undo` without an op, run again, puts back the item trashed before the
// one it just put back.
func TestUndoLatestAgainRestoresTheOneBefore(t *testing.T) {
	a, home := cleanApp(t)
	dmg := filepath.Join(home, "w", "old.dmg")
	note := filepath.Join(home, "w", "note.txt")
	write(t, note, 10)
	for _, req := range []clean.Request{{FindingIDs: []string{"test.dl"}}, {Paths: []string{note}}} {
		p, err := a.Plan(req)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := a.Approve(p.ID); err != nil {
			t.Fatal(err)
		}
		if res, err := a.Execute(context.Background(), p.ID, nil); err != nil || res.Done != 1 {
			t.Fatalf("%+v %v", res, err)
		}
	}
	for _, want := range []string{note, dmg} {
		if err := a.Undo(""); err != nil {
			t.Fatalf("undo for %s: %v", filepath.Base(want), err)
		}
		if _, err := os.Lstat(want); err != nil {
			t.Fatalf("%s is not back: %v", filepath.Base(want), err)
		}
	}
	if err := a.Undo(""); err == nil || !strings.Contains(err.Error(), "nothing to undo") {
		t.Fatalf("everything is back already: %v", err)
	}
}

// Only "regenerable" lets a plan of rebuildable caches skip the approval: a
// value ebb does not know, such as a capitalized "Never", asks like "never".
func TestUnknownAutoExecuteAsks(t *testing.T) {
	a, home := cleanApp(t)
	for _, v := range []string{"never", "Never", "off", ""} {
		if err := os.WriteFile(filepath.Join(home, ".config", "ebb", "config.toml"), []byte("[mcp]\nauto_execute = \""+v+"\"\n"), 0o600); err != nil {
			t.Fatal(err)
		}
		p, err := a.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "mcp"})
		if err != nil || !p.NeedsApproval {
			t.Errorf("auto_execute = %q: the plan runs without approval (%v)", v, err)
		}
	}
	if err := os.WriteFile(filepath.Join(home, ".config", "ebb", "config.toml"), []byte("[mcp]\nauto_execute = \"regenerable\"\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	if p, err := a.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "mcp"}); err != nil || p.NeedsApproval {
		t.Fatalf("regenerable: %+v %v", p, err)
	}
}

func TestPresetSelectsCategories(t *testing.T) {
	a, _ := cleanApp(t)
	var dev uint64
	for _, p := range a.Presets() {
		if p.ID == "dev-caches" {
			dev = p.Bytes
		}
	}
	if dev < 3<<20 {
		t.Fatalf("dev-caches preset bytes %d", dev)
	}
	p, err := a.Plan(clean.Request{Preset: "dev-caches"})
	if err != nil || len(p.Items) != 1 || p.Items[0].FindingID != "test.cache" {
		t.Fatalf("%+v %v", p, err)
	}
}

func TestIgnoreHidesUntilGrowth(t *testing.T) {
	a, home := cleanApp(t)
	if err := a.Ignore("test.cache"); err != nil {
		t.Fatal(err)
	}
	if fr, _ := a.Findings("", 0, false); hasFinding(fr.Findings, "test.cache") {
		t.Fatal("ignored finding still shown")
	}
	write(t, filepath.Join(home, "w", "cache", "more"), 3<<20)
	// A full scan: FSEvents hands a change over milliseconds after it happens.
	a.Scan(context.Background(), ScanOptions{Root: home, Full: true}, nil)
	if fr, _ := a.Findings("", 0, false); !hasFinding(fr.Findings, "test.cache") {
		t.Fatal("a finding that grew by half must come back")
	}
}

func TestNotesSurviveRescan(t *testing.T) {
	a, home := cleanApp(t)
	a.SetNote("finding:test.cache", "keep until Friday")
	a.SetNote("path:"+filepath.Join(home, "w"), "work stuff")
	a.Scan(context.Background(), ScanOptions{Root: home}, nil)
	fr, _ := a.Findings("", 0, false)
	for _, f := range fr.Findings {
		if f.ID == "test.cache" && f.UserNote != "keep until Friday" {
			t.Fatalf("%+v", f)
		}
	}
	ch, _ := a.Children(home, 10, false)
	for _, it := range ch.Items {
		if it.Name == "w" && it.Note != "work stuff" {
			t.Fatalf("%+v", it)
		}
	}
}

// A protection added after the plan was made holds when the plan runs.
func TestProtectAddedAfterThePlanHolds(t *testing.T) {
	a, home := cleanApp(t)
	p, err := a.Plan(clean.Request{FindingIDs: []string{"test.cache"}, Source: "cli"})
	if err != nil || p.NeedsApproval || p.Items[0].Blocked != "" {
		t.Fatalf("%+v %v", p, err)
	}
	s := a.Settings()
	s.Protect = []string{"~/w/cache"}
	if _, err := a.SaveSettings(s); err != nil {
		t.Fatal(err)
	}
	res, err := a.Execute(context.Background(), p.ID, nil)
	if _, serr := os.Stat(filepath.Join(home, "w", "cache", "blob")); err != nil || res.Refused != 1 || serr != nil {
		t.Fatalf("%+v %v, still there: %v", res, err, serr)
	}
}

func TestProtectBlocksPlan(t *testing.T) {
	a, home := cleanApp(t)
	s := a.Settings()
	s.Protect = []string{"~/w/cache"}
	if _, err := a.SaveSettings(s); err != nil {
		t.Fatal(err)
	}
	p, _ := a.Plan(clean.Request{Paths: []string{filepath.Join(home, "w", "cache")}})
	if p.Items[0].Blocked == "" {
		t.Fatalf("%+v", p.Items[0])
	}
}

func TestProtectionWritesAndCleanupShareOwnership(t *testing.T) {
	a, home := cleanApp(t)
	other, err := New(a.Env)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { <-other.BeginShutdown() })
	baseline := a.Settings()
	baseline.Protect = []string{"~/w/cache/**"}
	baseline, err = a.SaveSettings(baseline)
	if err != nil {
		t.Fatal(err)
	}
	p, err := a.Plan(clean.Request{Paths: []string{filepath.Join(home, "w", "cache", "blob")}})
	if err != nil || len(p.Items) != 1 || p.Items[0].Blocked == "" {
		t.Fatalf("fixture must only contain a kept file: %+v, %v", p, err)
	}

	release, err := other.lockCleanupProtection()
	if err != nil {
		t.Fatal(err)
	}
	_, conflict := a.Execute(context.Background(), p.ID, nil)
	release()
	if !errors.Is(conflict, ErrProtectionBusy) {
		t.Fatalf("cleanup entered while protection was being saved: %v", conflict)
	}

	checked := false
	var unchanged api.Settings
	var protectErr, otherErr error
	result, err := a.Execute(context.Background(), p.ID, func(event clean.Event) {
		if event.State != "running" {
			return
		}
		checked = true
		desired := baseline
		desired.Protect = []string{"~/w/cache/**", "~/another/**"}
		_, protectErr = other.SaveSettingsIfCurrent(baseline, desired)
		unchanged = other.Settings()
		desired = baseline
		desired.Threads++
		_, otherErr = other.SaveSettingsIfCurrent(baseline, desired)
	})
	if err != nil || !checked || result.Refused != 1 || !errors.Is(protectErr, ErrProtectionBusy) || otherErr != nil {
		t.Fatalf("cleanup=%+v err=%v checked=%t protection save=%v unrelated save=%v", result, err, checked, protectErr, otherErr)
	}
	if len(unchanged.Protect) != 1 || unchanged.Protect[0] != baseline.Protect[0] {
		t.Fatalf("refused save changed protection: %+v", unchanged)
	}
	fresh := other.Settings()
	desired := fresh
	desired.Protect = []string{"~/w/cache/**", "~/another/**"}
	if saved, err := other.SaveSettingsIfCurrent(fresh, desired); err != nil || len(saved.Protect) != 2 {
		t.Fatalf("protection did not save after cleanup: %+v, %v", saved, err)
	}
	if _, err := os.Stat(p.Items[0].Path); err != nil {
		t.Fatalf("kept file was changed: %v", err)
	}
}

func TestUndoRefreshesTheWorkingTreeAndFindings(t *testing.T) {
	a, home := cleanApp(t)
	path := filepath.Join(home, "w", "old.dmg")
	p, err := a.Plan(clean.Request{FindingIDs: []string{"test.dl"}})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(context.Background(), p.ID, nil)
	if err != nil || result.Done != 1 {
		t.Fatalf("%+v %v", result, err)
	}
	held, err := a.Last()
	if err != nil {
		t.Fatal(err)
	}
	before := held.Tree.Node(held.Tree.Root())
	if err = a.Undo(result.Ops[0].ID); err != nil {
		t.Fatal(err)
	}
	if held.Tree.Node(held.Tree.Root()) != before {
		t.Fatal("restore changed an existing reader's snapshot")
	}
	if _, ok := lookupScannedFixture(t, a, held, path); ok {
		t.Fatal("restore mutated the pre-restore tree")
	}
	last, err := a.Last()
	if err != nil {
		t.Fatal(err)
	}
	if _, ok := lookupScannedFixture(t, a, last, path); !ok {
		t.Fatal("restored file missing from working tree")
	}
	found := false
	for _, f := range last.Findings {
		if f.ID == "test.dl" {
			found = true
		}
	}
	if !found {
		t.Fatal("restored file missing from findings")
	}
	fresh, err := New(a.Env)
	if err != nil {
		t.Fatal(err)
	}
	saved, err := fresh.Last()
	if err != nil {
		t.Fatal(err)
	}
	if _, ok := lookupScannedFixture(t, fresh, saved, path); !ok {
		t.Fatal("restore tree not persisted")
	}
	a.mu.Lock()
	a.running = true
	a.mu.Unlock()
	if err := a.Undo(result.Ops[0].ID); !errors.Is(err, ErrScanRunning) {
		t.Fatalf("undo must serialize with scans: %v", err)
	}
}
