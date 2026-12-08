package clean

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func unownedPlan(t *testing.T, env *sys.Fake, target string, action finding.Action) *Plan {
	t.Helper()
	f := findingFor(target, finding.Regenerable, action)
	p, err := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}, Source: "cli"})
	if err != nil {
		t.Fatal(err)
	}
	p.Approved = true
	return p
}

func TestPlanKeepsAnUnownedFolderThatHoldsAGitRepository(t *testing.T) {
	unowned := finding.Action{Kind: "delete", Unowned: true}
	for name, tc := range map[string]struct {
		entry  string
		isFile bool
		want   string
	}{
		"nested work tree": {entry: "vendor/tool/.git/HEAD", want: "holds a Git repository (vendor/tool)"},
		"linked work tree": {entry: ".git", isFile: true, want: "is a Git repository"},
		"other case":       {entry: "checkout/.GIT/HEAD", want: "holds a Git repository (checkout)"},
	} {
		t.Run(name, func(t *testing.T) {
			env, home := sandboxEnv(t)
			target := filepath.Join(home, "Library", "Caches", "tool")
			mkfile(t, filepath.Join(target, "data"), 1<<10)
			mkfile(t, filepath.Join(target, tc.entry), 16)
			p := unownedPlan(t, env, target, unowned)
			if blocked := p.Items[0].Blocked; !strings.Contains(blocked, tc.want) || !strings.Contains(blocked, "Remove it in Browse") {
				t.Fatalf("blocked = %q", blocked)
			}
			res, err := executor(env).Execute(context.Background(), p, nil)
			if err != nil || res.Done != 0 || !exists(filepath.Join(target, "data")) {
				t.Fatalf("%+v %v", res, err)
			}
		})
	}
}

func TestUnownedGitCheckLeavesOtherCleanupsAlone(t *testing.T) {
	for name, tc := range map[string]struct {
		action finding.Action
		entry  string
	}{
		"named cache":    {action: finding.Action{Kind: "delete"}, entry: "index/.git/HEAD"},
		"bare mirror":    {action: finding.Action{Kind: "delete", Unowned: true}, entry: "repositories/tool-1a2b/HEAD"},
		"moved to Trash": {action: finding.Action{Kind: "trash", Unowned: true}, entry: "checkout/.git/HEAD"},
		"no repository":  {action: finding.Action{Kind: "delete", Unowned: true}, entry: "git/notes"},
	} {
		t.Run(name, func(t *testing.T) {
			env, home := sandboxEnv(t)
			target := filepath.Join(home, "Library", "Caches", "tool")
			mkfile(t, filepath.Join(target, tc.entry), 16)
			p := unownedPlan(t, env, target, tc.action)
			res, err := executor(env).Execute(context.Background(), p, nil)
			if err != nil || p.Items[0].Blocked != "" || res.Done != 1 || exists(target) {
				t.Fatalf("blocked=%q %+v %v", p.Items[0].Blocked, res, err)
			}
		})
	}
}

func TestExecuteRefusesARepositoryThatAppearedAfterTheReview(t *testing.T) {
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "Library", "Caches", "tool")
	mkfile(t, filepath.Join(target, "data"), 1<<10)
	p := unownedPlan(t, env, target, finding.Action{Kind: "delete", Unowned: true})
	if p.Items[0].Blocked != "" {
		t.Fatal(p.Items[0].Blocked)
	}
	if err := os.Symlink("/nowhere", filepath.Join(target, ".git")); err != nil {
		t.Fatal(err)
	}
	res, err := executor(env).Execute(context.Background(), p, nil)
	if err != nil || res.Refused != 1 || !exists(filepath.Join(target, "data")) || !strings.Contains(res.Ops[0].Error, "is a Git repository") {
		t.Fatalf("%+v %v", res, err)
	}
}
