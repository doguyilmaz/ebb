package clean

import (
	"context"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/sys"
)

// A scan can include other roots, but a sandbox must still confine mutations
// to its own home. Exercise execution, not just a string comparison helper.
func executeSandboxPath(t *testing.T, env *sys.Fake, target string) Result {
	t.Helper()
	return executeSandboxAction(t, env, target, "delete")
}

func executeSandboxAction(t *testing.T, env *sys.Fake, target, action string) Result {
	t.Helper()
	f := findingFor(target, finding.Regenerable, finding.Action{Kind: action})
	planner := planner(env, f)
	planner.Roots = []string{"/"}
	p, err := planner.Plan(Request{FindingIDs: []string{f.ID}})
	if err != nil {
		t.Fatal(err)
	}
	p.Approved = true
	if len(p.Items) != 1 || p.Items[0].Blocked != "" {
		t.Fatalf("fixture must reach the executor: %+v", p)
	}
	e := executor(env)
	e.Guard.Roots = []string{"/"}
	result, err := e.Execute(context.Background(), p, nil)
	if err != nil {
		t.Fatal(err)
	}
	return result
}

func TestSandboxAcceptsAnAliasOfItsHome(t *testing.T) {
	env, home := sandboxEnv(t)
	alias := filepath.Join(t.TempDir(), "home-alias")
	if err := os.Symlink(home, alias); err != nil {
		t.Fatal(err)
	}
	target := filepath.Join(home, "work", "cache")
	mkfile(t, target, 20)
	result := executeSandboxPath(t, env, filepath.Join(alias, "work", "cache"))
	if result.Done != 1 || exists(target) {
		t.Fatalf("same home under another spelling must work: %+v", result)
	}
}

func TestSandboxRejectsAParentLinkOutsideItsHome(t *testing.T) {
	env, home := sandboxEnv(t)
	outside := t.TempDir()
	target := filepath.Join(outside, "cache")
	mkfile(t, target, 20)
	alias := filepath.Join(home, "outside")
	if err := os.Symlink(outside, alias); err != nil {
		t.Fatal(err)
	}
	result := executeSandboxPath(t, env, filepath.Join(alias, "cache"))
	if result.Refused != 1 || !exists(target) {
		t.Fatalf("an in-home spelling must not authorize an outside object: %+v", result)
	}
}

func TestSandboxRemovesLeafLinkWithoutFollowingIt(t *testing.T) {
	env, home := sandboxEnv(t)
	outside := filepath.Join(t.TempDir(), "keep")
	mkfile(t, outside, 20)
	link := filepath.Join(home, "link")
	if err := os.Symlink(outside, link); err != nil {
		t.Fatal(err)
	}
	result := executeSandboxPath(t, env, link)
	if result.Done != 1 || exists(link) || !exists(outside) {
		t.Fatalf("only the reviewed link belongs to the sandbox: %+v", result)
	}
}

func TestSandboxRejectsHomePrefixSibling(t *testing.T) {
	env, home := sandboxEnv(t)
	sibling := home + "-outside"
	if err := os.Mkdir(sibling, 0o700); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(sibling) })
	target := filepath.Join(sibling, "cache")
	mkfile(t, target, 20)
	result := executeSandboxPath(t, env, target)
	if result.Refused != 1 || !exists(target) {
		t.Fatalf("a name prefix is not containment: %+v", result)
	}
}

func TestSandboxRejectsEmptyTrashLinkOutsideItsHomeAtReview(t *testing.T) {
	env, home := sandboxEnv(t)
	outside := t.TempDir()
	target := filepath.Join(outside, "keep")
	mkfile(t, target, 20)
	link := filepath.Join(home, ".Trash")
	if err := os.Symlink(outside, link); err != nil {
		t.Fatal(err)
	}
	f := findingFor(link, finding.Caution, finding.Action{Kind: "empty-trash"})
	p, err := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	if err != nil || len(p.Items) != 1 || p.Items[0].Blocked == "" {
		t.Fatalf("a Trash link must be blocked at review: %+v, %v", p, err)
	}
	p.Approved = true
	result, err := executor(env).Execute(context.Background(), p, nil)
	if err != nil {
		t.Fatal(err)
	}
	if result.Refused != 1 || !exists(target) || !exists(link) {
		t.Fatalf("emptying Trash must not follow a final link outside the sandbox: %+v", result)
	}
}

func TestSandboxAcceptsResolvedPathWhenHomeIsAnAlias(t *testing.T) {
	env, home := sandboxEnv(t)
	alias := filepath.Join(t.TempDir(), "home-alias")
	if err := os.Symlink(home, alias); err != nil {
		t.Fatal(err)
	}
	env.HomeDir = alias
	env.Envs[sys.HomeEnv] = alias
	target := filepath.Join(home, "work", "cache")
	mkfile(t, target, 20)
	result := executeSandboxPath(t, env, target)
	if result.Done != 1 || exists(target) {
		t.Fatalf("resolving the configured home must preserve containment: %+v", result)
	}
}
