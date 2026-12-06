package app

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"sync"
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/rules"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestBoundCanonicalHomeRetainsAliasHomeFindings(t *testing.T) {
	a, home, alias, _ := aliasHomeApp(t)
	identity, err := walk.CaptureScanRootIdentity(context.Background(), home)
	if err != nil {
		t.Fatal(err)
	}
	for _, opt := range []ScanOptions{{Root: alias, Full: true}, {Root: home, ExpectedRootIdentity: identity, Full: true}, {Root: filepath.Join(home, "Library/Caches"), Full: true}} {
		result, err := a.Scan(context.Background(), opt, nil)
		if err != nil {
			t.Fatal(err)
		}
		var found *finding.Finding
		for i := range result.Findings {
			if result.Findings[i].RuleID == "fixture.cache" {
				found = &result.Findings[i]
			}
		}
		if found == nil || len(found.Targets) != 1 || found.Alloc < 1<<20 {
			t.Fatalf("same home lost its cache finding when scanned as %q: %+v", opt.Root, result.Findings)
		}
		want := filepath.Join(home, "Library/Caches/fixture")
		if opt.Root == alias {
			want = filepath.Join(alias, "Library/Caches/fixture")
		}
		if found.Targets[0].Path != want {
			t.Fatalf("target escaped the actual scanned spelling: %q, want %q", found.Targets[0].Path, want)
		}
		guard := clean.Guard{Home: alias, Roots: []string{opt.Root}, Protect: []string{"~/Library/Caches/fixture"}}
		if guard.Check(want) == nil {
			t.Fatal("home spelling bypassed the user's protection")
		}
		if a.Env.Home() != alias {
			t.Fatal("analysis changed the application environment")
		}
	}
}

func aliasHomeApp(t *testing.T) (*App, string, string, *sys.Fake) {
	t.Helper()
	base, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	home, alias := filepath.Join(base, "home"), filepath.Join(base, "home-alias")
	write(t, filepath.Join(home, "Library/Caches/fixture/data"), 2<<20)
	if err := os.Symlink(home, alias); err != nil {
		t.Fatal(err)
	}
	env := &sys.Fake{HomeDir: alias, GOOS: "darwin", Envs: map[string]string{sys.HomeEnv: alias, sys.SandboxEnv: "1"}}
	a, err := New(env)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { <-a.BeginShutdown() })
	a.Rules = &rules.Set{Rules: []rules.Rule{{ID: "fixture.cache", Title: "Fixture cache", Safety: finding.Caution,
		Paths: []string{"~/Library/Caches/fixture"}, MinSize: 1, MinTarget: 1}}}
	return a, home, alias, env
}

func TestHomeRetargetDuringAnalysisDoesNotPublishFindings(t *testing.T) {
	for _, refresh := range []bool{false, true} {
		name := "scan"
		if refresh {
			name = "restore-refresh"
		}
		t.Run(name, func(t *testing.T) { verifyHomeRetargetRefused(t, refresh) })
	}
}

func verifyHomeRetargetRefused(t *testing.T, refresh bool) {
	t.Helper()
	a, home, alias, env := aliasHomeApp(t)
	if err := os.MkdirAll(filepath.Join(home, "Library/Developer/CoreSimulator/Devices"), 0700); err != nil {
		t.Fatal(err)
	}
	previous, err := a.Scan(context.Background(), ScanOptions{Root: home, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	saved := map[string][]byte{}
	for _, name := range []string{"last.json", "last.tree", "snapshots/index.json"} {
		path := filepath.Join(home, ".local/state/ebb", name)
		saved[path], err = os.ReadFile(path)
		if err != nil {
			t.Fatal(err)
		}
	}
	other := filepath.Join(filepath.Dir(home), "other-home")
	if err := os.Mkdir(other, 0700); err != nil {
		t.Fatal(err)
	}
	var mu sync.Mutex
	changed := false
	env.RunFn = func(_ string, name string, _ ...string) ([]byte, error) {
		mu.Lock()
		defer mu.Unlock()
		// This is a fake tool seam; no external command or simulator runs.
		if name == "xcrun" && !changed {
			if err := os.Remove(alias); err != nil {
				t.Fatal(err)
			}
			if err := os.Symlink(other, alias); err != nil {
				t.Fatal(err)
			}
			changed = true
		}
		return nil, sys.ErrSandbox
	}
	var result *ScanResult
	if refresh {
		err = a.refreshRestoredPath(filepath.Join(home, "Library/Caches/fixture/data"))
	} else {
		result, err = a.Scan(context.Background(), ScanOptions{Root: home, Full: true}, nil)
	}
	if !changed || !errors.Is(err, errInspectionHomeChanged) || result != nil {
		t.Fatalf("changed-home result escaped: %v %v %v", changed, result, err)
	}
	for path, before := range saved {
		after, err := os.ReadFile(path)
		if err != nil || !bytes.Equal(before, after) {
			t.Fatalf("rejected analysis changed saved state: %s %v", path, err)
		}
	}
	if err := os.Remove(alias); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(home, alias); err != nil {
		t.Fatal(err)
	}
	last, err := a.Last()
	if err != nil || last.Meta.ID != previous.Meta.ID {
		t.Fatalf("previous result not retained: %v", err)
	}
}

func TestCanonicalHomeMappingDoesNotClaimSiblingScan(t *testing.T) {
	a, home, alias, _ := aliasHomeApp(t)
	other := home + "-other"
	write(t, filepath.Join(other, "Library/Caches/fixture/data"), 2<<20)
	result, err := a.Scan(context.Background(), ScanOptions{Root: other, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	for _, f := range result.Findings {
		if f.RuleID == "fixture.cache" {
			t.Fatalf("unrelated sibling was treated as home: %+v", f)
		}
	}
	if a.Env.Home() != alias {
		t.Fatal("environment changed")
	}
}

func TestInspectionHomeMappingRejectsReplacedDirectory(t *testing.T) {
	a, home, _, _ := aliasHomeApp(t)
	env, validate := a.inspectionEnvironment(tree.New(a.Links.Real(home)))
	if env.Home() != home || validate() != nil {
		t.Fatal("original home did not match")
	}
	if err := os.Rename(home, home+"-original"); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(home, 0700); err != nil {
		t.Fatal(err)
	}
	if !errors.Is(validate(), errInspectionHomeChanged) {
		t.Fatal("replacement gained the original directory's mapping")
	}
}
