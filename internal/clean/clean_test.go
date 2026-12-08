package clean

import (
	"context"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func sandboxEnv(t *testing.T) (*sys.Fake, string) {
	t.Helper()
	home := t.TempDir()
	return &sys.Fake{HomeDir: home, GOOS: "darwin", Time: time.Now(),
		Envs:  map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"},
		RunFn: func(string, string, ...string) ([]byte, error) { return nil, errors.New("not running") }}, home
}

func mkfile(t *testing.T, p string, n int) {
	t.Helper()
	os.MkdirAll(filepath.Dir(p), 0o755)
	if err := os.WriteFile(p, make([]byte, n), 0o644); err != nil {
		t.Fatal(err)
	}
}

func exists(p string) bool { _, err := os.Lstat(p); return err == nil }

func planner(env *sys.Fake, fs ...finding.Finding) *Planner {
	return &Planner{Env: env, Findings: fs, Roots: []string{env.Home()}, AutoExecute: "regenerable"}
}

func findingFor(path string, s finding.Safety, a finding.Action) finding.Finding {
	return finding.Finding{ID: "f:" + filepath.Base(path), RuleID: "r", Title: "t", Category: "package-cache", Safety: s,
		Targets: []finding.Target{{Path: path, Bytes: 1 << 20, Alloc: 1 << 20}}, Actions: []finding.Action{a}}
}

func planFor(t *testing.T, env *sys.Fake, path string, s finding.Safety) *Plan {
	t.Helper()
	f := findingFor(path, s, finding.Action{Kind: "delete"})
	p, err := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}, Source: "cli"})
	if err != nil {
		t.Fatal(err)
	}
	p.Approved = true
	return p
}

func executor(env *sys.Fake) *Executor {
	return &Executor{Env: env, Log: OpenOpLog(sys.StateDir(env)), Trash: newTrasher(env), Guard: Guard{Home: env.Home(), Roots: []string{env.Home()}}}
}

func TestExecuteDeletes(t *testing.T) {
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "w", "cache")
	mkfile(t, filepath.Join(target, "f"), 1<<20)
	res, err := executor(env).Execute(context.Background(), planFor(t, env, target, finding.Regenerable), nil)
	if err != nil || res.Done != 1 || exists(target) || res.Freed != 1<<20 {
		t.Fatalf("%+v %v", res, err)
	}
}

func TestExecuteRefusesSwappedInode(t *testing.T) {
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "w", "cache")
	mkfile(t, filepath.Join(target, "f"), 1<<20)
	p := planFor(t, env, target, finding.Regenerable)
	os.RemoveAll(target)
	mkfile(t, filepath.Join(target, "other"), 1<<20)
	res, _ := executor(env).Execute(context.Background(), p, nil)
	if res.Refused != 1 || !exists(filepath.Join(target, "other")) {
		t.Fatalf("swapped target must be refused: %+v", res)
	}
}

func TestExecuteRefusesSymlinkSwap(t *testing.T) {
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "w", "cache")
	precious := filepath.Join(home, "w", "precious")
	mkfile(t, filepath.Join(target, "f"), 1<<20)
	mkfile(t, filepath.Join(precious, "keep"), 1<<20)
	p := planFor(t, env, target, finding.Regenerable)
	os.RemoveAll(target)
	os.Symlink(precious, target)
	res, _ := executor(env).Execute(context.Background(), p, nil)
	if !exists(filepath.Join(precious, "keep")) || res.Refused != 1 {
		t.Fatalf("followed a swapped-in symlink: %+v", res)
	}
}

func TestGuardProtectedPaths(t *testing.T) {
	g := Guard{Home: "/Users/h", Roots: []string{"/"}}
	for _, p := range []string{"/", "/System", "/System/Library/x", "/Users/h", "/Users/h/Documents", "/Users/h/Library",
		"/Users/h/Library/Keychains/login.keychain-db", "/usr/bin/ls", "/Applications", "/Users/h/Library/Mobile Documents/x",
		"/Users/h/Library/CloudStorage/Dropbox/a", "/etc/hosts", "/Volumes/Backup", "relative/x", "/Users/h/a/../../../etc",
		"/Users/h/Dropbox/a", "/Users/h/Google Drive/x", "/Library/Keychains/System.keychain"} {
		if err := g.Check(p); err == nil {
			t.Errorf("%s must be protected", p)
		}
	}
	for _, p := range []string{"/usr/local/x", "/Users/h/Library/Caches/x", "/Applications/Xcode-16.4.app", "/Users/h/.bun/install/cache"} {
		if err := g.Check(p); err != nil {
			t.Errorf("%s must be allowed: %v", p, err)
		}
	}
	g2 := Guard{Home: "/Users/h", Roots: []string{"/Users/h/Developer"}, Protect: []string{"~/Developer/keep/**"}}
	if g2.Check("/Users/h/.bun/x") == nil || g2.Check("/Users/h/Developer/keep/a") == nil || g2.Check("/Users/h/Developer/x/y") != nil {
		t.Fatal("roots and user protect list")
	}
	g3 := Guard{Home: "/Users/h", Roots: []string{"/Users/h/Developer"}, Protect: []string{"~/Developer/Work"}}
	if g3.Check("/Users/h/Developer/Work") == nil || g3.Check("/Users/h/Developer/Work/a/b") == nil || g3.Check("/Users/h/Developer/Workshop") != nil {
		t.Fatal("a plain protected path covers what is inside it, and only that")
	}
}

func TestPlanDefaultsBySafety(t *testing.T) {
	env, home := sandboxEnv(t)
	for _, n := range []string{"a", "b", "c"} {
		mkfile(t, filepath.Join(home, n, "f"), 10)
	}
	fs := []finding.Finding{
		findingFor(filepath.Join(home, "w", "a"), finding.UserData, finding.Action{Kind: "delete"}),
		findingFor(filepath.Join(home, "w", "b"), finding.System, finding.Action{Kind: "delete"}),
		findingFor(filepath.Join(home, "w", "c"), finding.Caution, finding.Action{Kind: "trash"}),
	}
	p, err := planner(env, fs...).Plan(Request{FindingIDs: []string{fs[0].ID, fs[1].ID, fs[2].ID}})
	if err != nil {
		t.Fatal(err)
	}
	kinds := map[string]string{}
	for _, it := range p.Items {
		kinds[filepath.Base(it.Path)] = it.Action.Kind
	}
	if kinds["a"] != "trash" || kinds["b"] != "manual" || kinds["c"] != "trash" {
		t.Fatalf("user data goes to the Trash, system is manual only: %v", kinds)
	}
}

func TestPlanFallbackWhenToolMissing(t *testing.T) {
	env, home := sandboxEnv(t)
	mkfile(t, filepath.Join(home, "w", "cache", "f"), 10)
	f := findingFor(filepath.Join(home, "w", "cache"), finding.Regenerable, finding.Action{Kind: "command", Argv: []string{"bun", "pm", "cache", "rm"}, Requires: "bun", Fallback: "delete"})
	p, _ := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	if p.Items[0].Action.Kind != "delete" || !strings.Contains(strings.Join(p.Items[0].Warnings, " "), "bun") {
		t.Fatalf("%+v", p.Items[0])
	}
	env.Bins = map[string]string{"bun": "/opt/bun"}
	p, _ = planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	if p.Items[0].Action.Kind != "command" || strings.Join(p.Items[0].Command, " ") != "bun pm cache rm" {
		t.Fatalf("%+v", p.Items[0])
	}
}

func TestPlanKeepsPrunedCacheWhenToolMissing(t *testing.T) {
	env, home := sandboxEnv(t)
	mkfile(t, filepath.Join(home, "w", "cache", "f"), 10)
	f := findingFor(filepath.Join(home, "w", "cache"), finding.Regenerable, finding.Action{Kind: "command", Argv: []string{"uv", "cache", "prune"}, Requires: "uv"})
	p, _ := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	if it := p.Items[0]; it.Action.Kind != "command" || !strings.Contains(it.Blocked, "uv cache prune") {
		t.Fatalf("%+v", it)
	}
}

func TestPlanBlockedWhileRunning(t *testing.T) {
	env, home := sandboxEnv(t)
	mkfile(t, filepath.Join(home, "w", "dd", "f"), 10)
	env.RunFn = func(_, name string, args ...string) ([]byte, error) {
		if name == "pgrep" && args[len(args)-1] == "Xcode" {
			return []byte("123\n"), nil
		}
		return nil, errors.New("no")
	}
	f := findingFor(filepath.Join(home, "w", "dd"), finding.Regenerable, finding.Action{Kind: "delete", Quit: []string{"Xcode"}})
	p, _ := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	if !strings.Contains(p.Items[0].Blocked, "Quit Xcode") {
		t.Fatalf("%+v", p.Items[0])
	}
}

// An app opened after the plan was made still holds its files when it runs.
func TestExecuteRefusesWhileOwnerRuns(t *testing.T) {
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "w", "dd")
	mkfile(t, filepath.Join(target, "f"), 10)
	busy := false
	env.RunFn = func(_, name string, args ...string) ([]byte, error) {
		if name == "pgrep" && busy && args[len(args)-1] == "Xcode" {
			return []byte("123\n"), nil
		}
		return nil, errors.New("no")
	}
	f := findingFor(target, finding.Regenerable, finding.Action{Kind: "delete", Quit: []string{"Xcode"}})
	p, _ := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	if p.Items[0].Blocked != "" {
		t.Fatalf("%+v", p.Items[0])
	}
	busy = true
	res, err := executor(env).Execute(context.Background(), p, nil)
	if err != nil || res.Refused != 1 || !strings.Contains(res.Ops[0].Error, "Quit Xcode") || !exists(filepath.Join(target, "f")) {
		t.Fatalf("%+v %v", res, err)
	}
}

// Emptying a Trash in the plan that also moves things to the Trash must not
// delete those for good, wherever their paths sort.
func TestEmptyTrashKeepsWhatThePlanTrashes(t *testing.T) {
	env, home := sandboxEnv(t)
	trash := filepath.Join(home, ".Trash")
	mkfile(t, filepath.Join(trash, "old.bin"), 1<<20)
	early := filepath.Join(home, ".Archive", "a.zip") // ".A" sorts before ".Trash"
	late := filepath.Join(home, "w", "b.zip")
	mkfile(t, early, 10)
	mkfile(t, late, 10)
	fs := []finding.Finding{findingFor(trash, finding.Caution, finding.Action{Kind: "empty-trash"}),
		findingFor(early, finding.Caution, finding.Action{Kind: "trash"}), findingFor(late, finding.Caution, finding.Action{Kind: "trash"})}
	p, err := planner(env, fs...).Plan(Request{FindingIDs: []string{fs[0].ID, fs[1].ID, fs[2].ID}})
	if err != nil {
		t.Fatal(err)
	}
	p.Approved = true
	ex := executor(env)
	res, err := ex.Execute(context.Background(), p, nil)
	if err != nil || res.Done != 3 {
		t.Fatalf("%+v %v", res, err)
	}
	for _, op := range res.Ops {
		if op.Action == "trash" {
			if err := Undo(env, ex.Log, op.ID); err != nil {
				t.Errorf("%s: %v", filepath.Base(op.Path), err)
			}
		}
	}
	if exists(filepath.Join(trash, "old.bin")) {
		t.Fatal("the Trash was not emptied")
	}
}

// Emptying a Trash removes a symlink in it, never what it points to, and
// leaves what the person protects.
func TestEmptyTrashKeepsLinkTargetsAndProtected(t *testing.T) {
	env, home := sandboxEnv(t)
	trash := filepath.Join(home, ".Trash")
	precious := filepath.Join(home, "w", "precious")
	mkfile(t, filepath.Join(precious, "keep"), 10)
	mkfile(t, filepath.Join(trash, "old.bin"), 1<<20)
	mkfile(t, filepath.Join(trash, "kept", "x"), 10)
	for _, l := range [][2]string{{precious, "dirlink"}, {filepath.Join(precious, "keep"), "filelink"}} {
		if err := os.Symlink(l[0], filepath.Join(trash, l[1])); err != nil {
			t.Fatal(err)
		}
	}
	f := findingFor(trash, finding.Caution, finding.Action{Kind: "empty-trash"})
	pl := planner(env, f)
	pl.Protect = []string{"~/.Trash/kept"}
	p, err := pl.Plan(Request{FindingIDs: []string{f.ID}})
	if err != nil {
		t.Fatal(err)
	}
	p.Approved = true
	ex := executor(env)
	ex.Guard.Protect = pl.Protect
	if _, err := ex.Execute(context.Background(), p, nil); err != nil {
		t.Fatal(err)
	}
	var left []string
	des, _ := os.ReadDir(trash)
	for _, d := range des {
		left = append(left, d.Name())
	}
	if strings.Join(left, " ") != "kept" || !exists(filepath.Join(precious, "keep")) {
		t.Fatalf("left in the Trash %q, link target there: %v", left, exists(filepath.Join(precious, "keep")))
	}
}

func TestNeedsApproval(t *testing.T) {
	env, home := sandboxEnv(t)
	mkfile(t, filepath.Join(home, "w", "r", "f"), 10)
	mkfile(t, filepath.Join(home, "w", "c", "f"), 10)
	reg := findingFor(filepath.Join(home, "w", "r"), finding.Regenerable, finding.Action{Kind: "delete"})
	cau := findingFor(filepath.Join(home, "w", "c"), finding.Caution, finding.Action{Kind: "trash"})
	if p, _ := planner(env, reg).Plan(Request{FindingIDs: []string{reg.ID}}); p.NeedsApproval {
		t.Fatal("regenerable-only plans may run without a second confirmation")
	}
	if p, _ := planner(env, reg, cau).Plan(Request{FindingIDs: []string{reg.ID, cau.ID}}); !p.NeedsApproval {
		t.Fatal("anything riskier needs approval")
	}
	pl := planner(env, reg)
	pl.AutoExecute = "never"
	if p, _ := pl.Plan(Request{FindingIDs: []string{reg.ID}}); !p.NeedsApproval {
		t.Fatal("auto_execute=never always asks")
	}
	p, _ := planner(env, reg, cau).Plan(Request{FindingIDs: []string{reg.ID, cau.ID}})
	if _, err := executor(env).Execute(context.Background(), p, nil); !errors.Is(err, ErrNeedsApproval) {
		t.Fatalf("unapproved plan executed: %v", err)
	}
}

func TestExpiredPlan(t *testing.T) {
	env, home := sandboxEnv(t)
	mkfile(t, filepath.Join(home, "w", "x", "f"), 10)
	p := planFor(t, env, filepath.Join(home, "w", "x"), finding.Regenerable)
	p.Expires = time.Now().Add(-time.Second)
	if _, err := executor(env).Execute(context.Background(), p, nil); !errors.Is(err, ErrExpired) {
		t.Fatalf("%v", err)
	}
}

func TestTrashAndUndo(t *testing.T) {
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "w", "old.dmg")
	mkfile(t, target, 1000)
	f := findingFor(target, finding.Caution, finding.Action{Kind: "trash"})
	p, _ := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	p.Approved = true
	ex := executor(env)
	res, err := ex.Execute(context.Background(), p, nil)
	if err != nil || res.Done != 1 || exists(target) || res.Ops[0].TrashURL == "" {
		t.Fatalf("%+v %v", res, err)
	}
	if err := Undo(env, ex.Log, res.Ops[0].ID); err != nil || !exists(target) {
		t.Fatalf("undo: %v", err)
	}
	ops, _ := ex.Log.List(10)
	if len(ops) != 2 || ops[0].Action != "undo" {
		t.Fatalf("oplog %+v", ops)
	}
}

func TestManualNeverExecuted(t *testing.T) {
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "w", "Docker.raw")
	mkfile(t, target, 1000)
	f := findingFor(target, finding.Caution, finding.Action{Kind: "manual", Hint: "docker system prune"})
	p, _ := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	p.Approved = true
	res, _ := executor(env).Execute(context.Background(), p, nil)
	if !exists(target) || res.Done != 0 || res.Manual != 1 {
		t.Fatalf("%+v", res)
	}
}

func TestRefuseRoot(t *testing.T) {
	env, home := sandboxEnv(t)
	mkfile(t, filepath.Join(home, "w", "x", "f"), 10)
	ex := executor(env)
	ex.euid = func() int { return 0 }
	if _, err := ex.Execute(context.Background(), planFor(t, env, filepath.Join(home, "w", "x"), finding.Regenerable), nil); err == nil {
		t.Fatal("running as root must be refused")
	}
}

func TestSandboxRefusesOutsideHome(t *testing.T) {
	env, _ := sandboxEnv(t)
	outside := t.TempDir()
	mkfile(t, filepath.Join(outside, "f"), 10)
	ex := executor(env)
	ex.Guard.Roots = []string{"/"}
	p := planFor(t, env, outside, finding.Regenerable)
	res, _ := ex.Execute(context.Background(), p, nil)
	if !exists(filepath.Join(outside, "f")) || res.Done != 0 {
		t.Fatal("a sandboxed session deleted outside its home")
	}
}

func TestNestedItemsDeduped(t *testing.T) {
	env, home := sandboxEnv(t)
	mkfile(t, filepath.Join(home, "w", "a", "b", "f"), 10)
	outer := findingFor(filepath.Join(home, "w", "a"), finding.Regenerable, finding.Action{Kind: "delete"})
	inner := findingFor(filepath.Join(home, "w", "a", "b"), finding.Regenerable, finding.Action{Kind: "delete"})
	inner.ID = "inner"
	p, _ := planner(env, outer, inner).Plan(Request{FindingIDs: []string{inner.ID, outer.ID}})
	if len(p.Items) != 1 || p.Items[0].Path != filepath.Join(home, "w", "a") {
		t.Fatalf("%+v", p.Items)
	}
}

// Sorted by bytes, "b-c" and "b.d" fall between "b" and "b/x": the folder's
// contents are not next to it, yet they go with it.
func TestNestedItemsDedupedPastSiblings(t *testing.T) {
	env, home := sandboxEnv(t)
	w := filepath.Join(home, "w")
	for _, d := range []string{"b/x", "b-c", "b.d"} {
		mkfile(t, filepath.Join(w, d, "f"), 10)
	}
	var fs []finding.Finding
	var ids []string
	for _, rel := range []string{"b/x", "b", "b-c", "b.d", "b"} {
		f := findingFor(filepath.Join(w, rel), finding.Regenerable, finding.Action{Kind: "delete"})
		f.ID = rel
		if slices.Contains(ids, rel) {
			f.ID = rel + " again"
		}
		fs, ids = append(fs, f), append(ids, f.ID)
	}
	p, err := planner(env, fs...).Plan(Request{FindingIDs: ids})
	if err != nil {
		t.Fatal(err)
	}
	var got []string
	for _, it := range p.Items {
		rel, _ := filepath.Rel(w, it.Path)
		got = append(got, rel)
	}
	if strings.Join(got, " ") != "b b-c b.d" || p.Bytes != 3<<20 || p.Items[0].FindingID != "b" {
		t.Fatalf("items %q, %d bytes: b/x goes with b and counts once, the first b wins", got, p.Bytes)
	}
	res, err := executor(env).Execute(context.Background(), p, nil)
	if err != nil || res.Done != 3 || res.Refused != 0 || res.Freed != 3<<20 {
		t.Fatalf("%+v %v", res, err)
	}
}

func TestPlanArbitraryPathIsCautiousTrash(t *testing.T) {
	env, home := sandboxEnv(t)
	mkfile(t, filepath.Join(home, "w", "stuff", "f"), 10)
	p, err := planner(env).Plan(Request{Paths: []string{filepath.Join(home, "w", "stuff")}})
	if err != nil || len(p.Items) != 1 || p.Items[0].Action.Kind != "trash" || p.Items[0].Safety != finding.Caution || !p.NeedsApproval {
		t.Fatalf("%+v %v", p, err)
	}
}

func TestGuardCaseVariants(t *testing.T) {
	g := Guard{Home: "/Users/h", Roots: []string{"/"}}
	for _, p := range []string{"/users/h/library/keychains/x", "/SYSTEM/Library/x", "/users/h/Documents", "/Users/H/Library/Mobile Documents/x", "/USR/bin/x"} {
		if err := g.Check(p); err == nil {
			t.Errorf("APFS ignores case, so %s is protected too", p)
		}
	}
}

// APFS takes a name with composed letters (NFC, as typed) and one with
// decomposed letters (NFD, as Finder often stores them) for the same name.
func TestGuardProtectListIgnoresUnicodeNormalization(t *testing.T) {
	home := t.TempDir()
	composed, decomposed := "M\u00fcller", "Mu\u0308ller"
	mkfile(t, filepath.Join(home, "Arbeit", "Kunden", decomposed, "x"), 10)
	for _, c := range []struct{ protect, path string }{
		{"~/Arbeit/Kunden/" + composed, "Arbeit/Kunden/" + decomposed},
		{"~/Arbeit/Kunden/" + composed, "Arbeit/Kunden/" + decomposed + "/x"},
		{"~/Arbeit/Kunden/" + composed + "/**", "Arbeit/Kunden/" + decomposed + "/x"},
		{"~/Arbeit/Kunden/" + decomposed, "Arbeit/Kunden/" + composed + "/x"},
		{"~/Arbeit/Kunden/" + composed + "/Akten", "Arbeit/Kunden/" + decomposed},
	} {
		g := Guard{Home: home, Roots: []string{home}, Protect: []string{c.protect}}
		if err := g.Check(filepath.Join(home, c.path)); err == nil {
			t.Errorf("protect %+q does not cover %+q", c.protect, c.path)
		}
	}
	g := Guard{Home: home, Roots: []string{home}, Protect: []string{"~/Arbeit/Kunden/" + composed}}
	if err := g.Check(filepath.Join(home, "Arbeit", "Kunden", "Mueller")); err != nil {
		t.Fatalf("another name stays allowed: %v", err)
	}
}

func TestGuardSymlinkIntoProtected(t *testing.T) {
	_, home := sandboxEnv(t)
	keychains := filepath.Join(home, "Library", "Keychains")
	mkfile(t, filepath.Join(keychains, "login.keychain-db"), 10)
	os.MkdirAll(filepath.Join(home, "w"), 0o755)
	if err := os.Symlink(keychains, filepath.Join(home, "w", "alias")); err != nil {
		t.Fatal(err)
	}
	g := Guard{Home: home, Roots: []string{home}}
	if err := g.Check(filepath.Join(home, "w", "alias", "login.keychain-db")); err == nil {
		t.Fatal("a symlinked parent must not lead into a protected folder")
	}
}

func TestExecuteDeleteRechecksAfterRename(t *testing.T) {
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "w", "cache")
	mkfile(t, filepath.Join(target, "f"), 1<<20)
	ex := executor(env)
	var intentBeforeReceipt bool
	res, err := ex.Execute(context.Background(), planFor(t, env, target, finding.Regenerable), func(event Event) {
		if event.State == "done" {
			intentBeforeReceipt = ex.Log.HasPendingDeletion()
		}
	})
	if err != nil || res.Done != 1 || exists(target) || !intentBeforeReceipt || ex.Log.HasPendingDeletion() {
		t.Fatalf("%+v %v", res, err)
	}
	des, _ := os.ReadDir(filepath.Join(home, "w"))
	for _, d := range des {
		if strings.HasPrefix(d.Name(), ".ebb-delete-") {
			t.Fatal("temporary name left behind")
		}
	}
}

// A delete that cannot remove everything (here a read-only folder inside)
// leaves the rest under its own name, where the person and the next scan
// still see it, not under the private name it was moved to.
func TestExecuteDeleteFailureLeavesTheRestInPlace(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root removes read-only folders")
	}
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "w", "cache")
	mkfile(t, filepath.Join(target, "ro", "f"), 1<<20)
	mkfile(t, filepath.Join(target, "rw", "g"), 1<<20)
	p := planFor(t, env, target, finding.Regenerable)
	ro := filepath.Join(target, "ro")
	if err := os.Chmod(ro, 0o555); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		filepath.WalkDir(filepath.Join(home, "w"), func(p string, d os.DirEntry, err error) error {
			if err == nil && d.IsDir() {
				os.Chmod(p, 0o755)
			}
			return nil
		})
	})
	var failed string
	res, err := executor(env).Execute(context.Background(), p, func(e Event) {
		if e.State == "failed" {
			failed = e.Err
		}
	})
	if err != nil || res.Failed != 1 {
		t.Fatalf("%+v %v", res, err)
	}
	des, _ := os.ReadDir(filepath.Join(home, "w"))
	for _, d := range des {
		if strings.HasPrefix(d.Name(), ".ebb-delete-") {
			t.Fatalf("what could not be removed hides in %s", d.Name())
		}
	}
	if !exists(filepath.Join(ro, "f")) || strings.Contains(failed, ".ebb-delete-") || !strings.Contains(failed, "permission denied") {
		t.Fatalf("the rest stays at %s (%v), failure reads %q", target, exists(filepath.Join(ro, "f")), failed)
	}
}

func TestGuardVolumeRootChildren(t *testing.T) {
	g := Guard{Home: "/Users/h", Roots: []string{"/", "/System/Volumes/Data"}}
	for _, p := range []string{"/System/Volumes/Data/.DocumentRevisions-V100", "/.Spotlight-V100", "/private", "/private/var",
		"/var", "/tmp", "/private/tmp", "/System/Volumes/Data/private/var", "/Volumes/Backup"} {
		if err := g.Check(p); err == nil {
			t.Errorf("%s must be protected", p)
		}
	}
	if err := g.Check("/private/var/folders/xy/T/cache"); err != nil {
		t.Errorf("deep temp folders stay allowed: %v", err)
	}
}

// Paths under the data volume reach it through firmlinks (/Users, /private):
// their parent chain never passes /System/Volumes/Data, yet they are inside it.
func TestGuardFirmlinkedPathInsideDataVolume(t *testing.T) {
	if _, err := os.Stat(dataVolume); err != nil {
		t.Skip("no data volume")
	}
	dir := t.TempDir()
	f := filepath.Join(dir, "cache.bin")
	if err := os.WriteFile(f, []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}
	g := Guard{Home: filepath.Join(dir, "home"), Roots: []string{dataVolume}}
	if err := g.Check(f); err != nil {
		t.Fatalf("a file on the scanned data volume is inside it: %v", err)
	}
	if err := (Guard{Home: g.Home, Roots: []string{filepath.Join(dir, "elsewhere")}}).Check(f); err == nil {
		t.Fatal("a file outside a folder root is still outside")
	}
}

func TestGuardFileDirectlyInHomeIsFine(t *testing.T) {
	home := t.TempDir()
	zip := filepath.Join(home, "archive.zip")
	if err := os.WriteFile(zip, []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(filepath.Join(home, "Work"), 0o755); err != nil {
		t.Fatal(err)
	}
	g := Guard{Home: home, Roots: []string{home}}
	if err := g.Check(zip); err != nil {
		t.Fatalf("a file in the home folder is not a top-level folder: %v", err)
	}
	if err := g.Check(filepath.Join(home, "Work")); err == nil {
		t.Fatal("a folder directly in home stays protected")
	}
}

// A data-volume root covers the data volume, not every disk mounted under it.
func TestGuardOtherDiskIsOutsideDataVolume(t *testing.T) {
	if _, err := os.Stat(dataVolume); err != nil {
		t.Skip("no data volume")
	}
	g := Guard{Home: t.TempDir(), Roots: []string{dataVolume}}
	if err := g.Check("/dev/null"); err == nil {
		t.Fatal("a path on another device is outside the scanned data volume")
	}
}

func TestGuardRefusesFoldersHoldingProtectedOnes(t *testing.T) {
	home := t.TempDir()
	for _, d := range []string{"Projects/acme/secret", "Projects/other"} {
		if err := os.MkdirAll(filepath.Join(home, d), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	g := Guard{Home: home, Roots: []string{home}, Protect: []string{"~/Projects/acme/secret/**"}}
	for _, p := range []string{"Projects/acme", "Projects/acme/secret"} {
		if err := g.Check(filepath.Join(home, p)); err == nil {
			t.Fatalf("%s holds a protected folder", p)
		}
	}
	if err := g.Check(filepath.Join(home, "Projects", "other")); err != nil {
		t.Fatalf("an unrelated folder is fine: %v", err)
	}
}

func TestGuardProtectsExactEscapedFolderAndItsAncestors(t *testing.T) {
	home := t.TempDir()
	parent := `Projects/Studio [A]/{B}`
	folder := parent + `/Exports*?/S\T `
	child := folder + "/index.txt"
	siblings := []string{parent + "/Other", parent + `/Exports*?/S\\T `, "Projects/Studio A/{B}/Exports12/index.txt"}
	for _, p := range append([]string{child}, siblings...) {
		mkfile(t, filepath.Join(home, p), 1)
	}
	g := Guard{Home: home, Roots: []string{home}, Protect: []string{`~/Projects/Studio \[A\]/\{B\}/Exports\*\?/S\\T /**`}}
	for _, p := range []string{child, folder, filepath.Dir(folder), parent} {
		if err := g.Check(filepath.Join(home, p)); err == nil || !strings.Contains(err.Error(), "protect list") {
			t.Errorf("%q must stay protected by the selected folder: %v", p, err)
		}
	}
	for _, p := range siblings {
		if err := g.Check(filepath.Join(home, p)); err != nil {
			t.Errorf("%q is outside the selected folder: %v", p, err)
		}
	}
}

func TestGuardKeepsEbbsOwnFiles(t *testing.T) {
	home := t.TempDir()
	state := filepath.Join(home, ".local", "state", "ebb")
	if err := os.MkdirAll(state, 0o755); err != nil {
		t.Fatal(err)
	}
	g := Guard{Home: home, Roots: []string{home}, Keep: []string{state}}
	for _, p := range []string{state, filepath.Join(state, "oplog.jsonl"), filepath.Join(home, ".local", "state")} {
		if err := g.Check(p); err == nil {
			t.Fatalf("%s is ebb's own state", p)
		}
	}
}

func TestPlanOnlyWhatTheScanVouchesFor(t *testing.T) {
	env, home := sandboxEnv(t)
	for _, d := range []string{"a/cache", "b/sync/x", "c/disk", "d/holder/inner", "e/unscanned"} {
		mkfile(t, filepath.Join(home, d, "f"), 10)
	}
	tr := tree.New(home)
	tr.Write(func(w *tree.Writer) {
		dir := func(parent tree.ID, name string, f tree.Flag) tree.ID { return w.AddDir(parent, []byte(name), 0, f) }
		dir(dir(0, "a", 0), "cache", 0)
		dir(dir(dir(0, "b", 0), "sync", tree.FlagSyncRoot), "x", 0)
		dir(dir(0, "c", 0), "disk", tree.FlagMount)
		dir(dir(dir(0, "d", 0), "holder", 0), "inner", tree.FlagMount)
		dir(0, "e", 0)
	})
	tr.Finish()
	pl := planner(env)
	pl.Tree = tr
	want := map[string]string{
		"a/cache":     "",
		"b/sync/x":    "cloud-synced",
		"c/disk":      "mounted disk",
		"d/holder":    "holds a mounted disk",
		"e/unscanned": "not in the last scan",
	}
	var paths []string
	for rel := range want {
		paths = append(paths, filepath.Join(home, rel))
	}
	p, err := pl.Plan(Request{Paths: paths, Source: "cli"})
	if err != nil {
		t.Fatal(err)
	}
	if len(p.Items) != len(want) {
		t.Fatalf("items %d", len(p.Items))
	}
	for _, it := range p.Items {
		rel, _ := filepath.Rel(home, it.Path)
		if w := want[rel]; w == "" && it.Blocked != "" || !strings.Contains(it.Blocked, w) {
			t.Errorf("%s: blocked %q, want %q", rel, it.Blocked, w)
		}
	}
}

func TestPlanKeepsConventionalCloudFiles(t *testing.T) {
	env, home := sandboxEnv(t)
	cloud := filepath.Join(home, "MEGA", "Projects", "delivery.bin")
	nearby := filepath.Join(home, "MEGA archive", "Projects", "delivery.bin")
	for _, path := range []string{cloud, nearby} {
		mkfile(t, path, 1<<20)
	}
	scan, err := walk.Scan(context.Background(), walk.Options{Root: home}, 0, nil)
	if err != nil {
		t.Fatal(err)
	}
	for _, path := range []string{cloud, nearby} {
		if _, ok := scan.Tree.Lookup(path); !ok {
			t.Fatalf("scan did not report %s", path)
		}
	}
	pl := planner(env)
	pl.Tree = scan.Tree
	plan, err := pl.Plan(Request{Paths: []string{cloud, nearby}, Source: "cli"})
	if err != nil {
		t.Fatal(err)
	}
	if len(plan.Items) != 2 {
		t.Fatalf("expected both reviewed items, got %+v", plan.Items)
	}
	for _, item := range plan.Items {
		switch item.Path {
		case cloud:
			if !strings.Contains(item.Blocked, "cloud") {
				t.Errorf("MEGA file must stay in place, got %q", item.Blocked)
			}
		case nearby:
			if item.Blocked != "" {
				t.Errorf("similarly named local folder must remain eligible, got %q", item.Blocked)
			}
		default:
			t.Errorf("unexpected review target %q", item.Path)
		}
	}
}

func TestUninstallPlan(t *testing.T) {
	env, home := sandboxEnv(t)
	bundle := filepath.Join(home, "Applications", "Notely.app")
	agent := filepath.Join(home, "Library", "LaunchAgents", "com.example.Notely.helper.plist")
	support := filepath.Join(home, "Library", "Application Support", "Notely")
	mkfile(t, filepath.Join(bundle, "Contents", "MacOS", "Notely"), 2<<20)
	mkfile(t, agent, 300)
	mkfile(t, filepath.Join(support, "db"), 2<<20)
	var ran []string
	busy := false
	env.ProcessesFn = func(context.Context) ([]sys.ProcessIdentity, error) {
		if busy {
			return []sys.ProcessIdentity{{PID: 123, Executable: filepath.Join(bundle, "Contents", "MacOS", "Notely")}}, nil
		}
		return nil, nil
	}
	env.RunFn = func(_ string, name string, args ...string) ([]byte, error) {
		ran = append(ran, name+" "+strings.Join(args, " "))
		if name == "pgrep" && busy {
			return []byte("123\n"), nil
		}
		return nil, errors.New("not running")
	}
	notely := apps.App{Name: "Notely", BundleID: "com.example.Notely", Executable: "Notely", Path: bundle, Bytes: 2 << 20,
		Leftovers: []finding.Target{{Path: agent, Bytes: 4096}, {Path: support, Bytes: 2 << 20}}}
	pl := planner(env)
	pl.Apps = []apps.App{notely, {Name: "Safari", BundleID: "com.apple.Safari", Apple: true, Path: "/Applications/Safari.app"},
		{Name: "Store", BundleID: "com.example.Store", RootOwned: true, Path: filepath.Join(home, "Applications", "Store.app")}}
	pl.Tree = scanTree(t, home)

	if _, err := pl.Plan(Request{App: "safari"}); err == nil || !strings.Contains(err.Error(), "does not uninstall") {
		t.Fatalf("Apple apps are never uninstalled: %v", err)
	}
	if p, err := pl.Plan(Request{App: "com.example.store"}); err == nil && p.Items[0].Action.Kind != "manual" {
		t.Fatalf("a privileged bundle whose permissions cannot be verified stays manual: %+v", p.Items[0])
	}
	busy = true
	p, err := pl.Plan(Request{App: "Notely"})
	if err != nil {
		t.Fatal(err)
	}
	if len(p.Items) != 3 || !strings.Contains(p.Items[0].Blocked, "Quit Notely") {
		t.Fatalf("while it runs nothing goes: %+v", p.Items)
	}
	busy = false
	p, err = pl.Plan(Request{App: "Notely"})
	if err != nil || !p.NeedsApproval {
		t.Fatalf("an uninstall always waits for the person: %+v %v", p, err)
	}
	for _, it := range p.Items {
		if it.Path == agent {
			if it.Action.Kind != "manual" || it.Action.Unload || it.Action.Hint == "" {
				t.Fatalf("an unverified configuration must stay for a separate app review: %+v", it)
			}
			continue
		}
		if it.Blocked != "" || it.Action.Kind != "trash" {
			t.Fatalf("%+v", it)
		}
	}
	p.Approved = true
	res, err := executor(env).Execute(context.Background(), p, nil)
	if err != nil || res.Done != 2 || res.Manual != 1 || exists(bundle) || !exists(agent) || exists(support) {
		t.Fatalf("%+v %v", res, err)
	}
	if slices.ContainsFunc(ran, func(c string) bool {
		return strings.HasPrefix(c, "launchctl ")
	}) {
		t.Fatalf("ran %q", ran)
	}
}

func TestExecutorRefusesServiceControlWithoutAnInspection(t *testing.T) {
	env, home := sandboxEnv(t)
	file := filepath.Join(home, "Library", "LaunchAgents", "fixture.plist")
	mkfile(t, file, 32)
	env.RunFn = func(string, string, ...string) ([]byte, error) {
		t.Fatal("an unverified action ran an external command")
		return nil, nil
	}
	it := Item{Path: file, Action: finding.Action{Kind: "trash", Unload: true}}
	if _, err := executor(env).run(context.Background(), it); err == nil || !exists(file) {
		t.Fatalf("unverified service action did not keep its file: %v", err)
	}
}

func TestRunningMatchesLongNamesByCommandLine(t *testing.T) {
	env, _ := sandboxEnv(t)
	var got []string
	env.RunFn = func(_ string, _ string, args ...string) ([]byte, error) { got = args; return nil, errors.New("no") }
	running(env, "Short")
	if got[0] != "-x" {
		t.Fatalf("%q", got)
	}
	running(env, "A Very Long Helper (Renderer)")
	if got[0] != "-f" || got[1] != `/A Very Long Helper \(Renderer\)( |$)` {
		t.Fatalf("%q", got)
	}
}

func scanTree(t *testing.T, root string) *tree.Tree {
	t.Helper()
	res, err := walk.Scan(context.Background(), walk.Options{Root: root}, time.Hour, nil)
	if err != nil {
		t.Fatal(err)
	}
	return res.Tree
}

func TestCommandRunsInAnEmptyFolder(t *testing.T) {
	env, home := sandboxEnv(t)
	mkfile(t, filepath.Join(home, "w", "cache", "f"), 10)
	env.Bins = map[string]string{"bun": "/opt/bun"}
	var dir, pkg string
	var entries int
	env.RunFn = func(d, name string, _ ...string) ([]byte, error) {
		if name == "bun" {
			dir = d
			des, _ := os.ReadDir(d)
			entries = len(des)
			b, _ := os.ReadFile(filepath.Join(d, "package.json"))
			pkg = string(b)
		}
		return nil, nil
	}
	f := findingFor(filepath.Join(home, "w", "cache"), finding.Regenerable, finding.Action{Kind: "command", Argv: []string{"bun", "pm", "cache", "rm"}, Requires: "bun"})
	p, _ := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	p.Approved = true
	if _, err := executor(env).Execute(context.Background(), p, nil); err != nil {
		t.Fatal(err)
	}
	cwd, _ := os.Getwd()
	// bun pm refuses to run outside a project, so the folder holds an empty one and nothing else.
	if dir == "" || dir == cwd || entries != 1 || strings.TrimSpace(pkg) != "{}" {
		t.Fatalf("ran in %q with %d entries, package.json %q", dir, entries, pkg)
	}
	if _, err := os.Stat(dir); !os.IsNotExist(err) {
		t.Fatalf("working folder left behind: %v", err)
	}
}

func TestCommandFailureSaysWhatTheToolSaid(t *testing.T) {
	env, home := sandboxEnv(t)
	mkfile(t, filepath.Join(home, "w", "cache", "f"), 10)
	env.Bins = map[string]string{"bun": "/opt/bun"}
	env.RunFn = func(_, name string, _ ...string) ([]byte, error) {
		return nil, &exec.ExitError{Stderr: []byte("error: the cache is locked\nnote: try again later\n")}
	}
	f := findingFor(filepath.Join(home, "w", "cache"), finding.Regenerable, finding.Action{Kind: "command", Argv: []string{"bun", "pm", "cache", "rm"}, Requires: "bun"})
	p, _ := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	p.Approved = true
	var failed string
	if _, err := executor(env).Execute(context.Background(), p, func(e Event) {
		if e.State == "failed" {
			failed = e.Err
		}
	}); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(failed, "the cache is locked") {
		t.Fatalf("failure reads %q", failed)
	}
}

func TestSelectiveUninstallUsesExactApplicationAndKeepsSharedData(t *testing.T) {
	env, home := sandboxEnv(t)
	bundle := filepath.Join(home, "Applications", "Notely.app")
	second := filepath.Join(home, "Applications", "Other Notely.app")
	support := filepath.Join(home, "Library", "Application Support", "Notely")
	shared := filepath.Join(home, "Library", "Group Containers", "group.com.example.Notely")
	for _, p := range []string{bundle, second, support, shared} {
		mkfile(t, filepath.Join(p, "data"), 10)
	}
	pl := planner(env)
	pl.Tree = scanTree(t, home)
	pl.Apps = []apps.App{
		{Name: "Notely", BundleID: "com.example.Notely", Path: bundle, Leftovers: []finding.Target{{Path: support}, {Path: shared}}, SharedPaths: []string{shared}},
		{Name: "Notely", BundleID: "com.example.Notely", Path: second},
	}
	if _, err := pl.Plan(Request{App: "com.example.Notely"}); err == nil {
		t.Fatal("ambiguous bundle identity accepted")
	}
	selected := []string{support}
	plan, err := pl.Plan(Request{App: bundle, AppPaths: &selected})
	if err != nil || len(plan.Items) != 1 || plan.Items[0].Path != support || !plan.NeedsApproval {
		t.Fatalf("selective uninstall: %+v %v", plan, err)
	}
	outside := []string{second}
	if _, err := pl.Plan(Request{App: bundle, AppPaths: &outside}); err == nil {
		t.Fatal("unrelated application path accepted")
	}
	empty := []string{}
	if _, err := pl.Plan(Request{App: bundle, AppPaths: &empty}); !errors.Is(err, ErrEmptyPlan) {
		t.Fatalf("explicit empty selection became full uninstall: %v", err)
	}
	if _, err := pl.Plan(Request{AppPaths: &selected}); err == nil {
		t.Fatal("selection without app identity accepted")
	}
	plan, err = pl.Plan(Request{App: bundle})
	if err != nil {
		t.Fatal(err)
	}
	for _, it := range plan.Items {
		if it.Path == shared && it.Action.Kind != "manual" {
			t.Fatal("shared app data scheduled for removal")
		}
	}
}

func TestRootOwnershipFlagDoesNotOverrideNativeDeletePermissions(t *testing.T) {
	env, home := sandboxEnv(t)
	bundle := filepath.Join(home, "Applications", "Accessible.app")
	mkfile(t, filepath.Join(bundle, "Contents", "MacOS", "Accessible"), 1024)
	if !apps.CanTrashBundle(bundle) {
		t.Skip("native platform cannot verify deletion rights")
	}
	pl := planner(env)
	pl.Tree = scanTree(t, home)
	pl.Apps = []apps.App{{Name: "Accessible", BundleID: "com.example.Accessible", Path: bundle, RootOwned: true}}
	plan, err := pl.Plan(Request{App: bundle})
	if err != nil || len(plan.Items) != 1 || plan.Items[0].Action.Kind != "trash" || !plan.NeedsApproval {
		t.Fatalf("accessible bundle: %+v %v", plan, err)
	}
}
