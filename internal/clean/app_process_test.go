package clean

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestAppRunningChecksSelectedBundleNotCommonExecutableName(t *testing.T) {
	env, home := sandboxEnv(t)
	bundle := filepath.Join(home, "Applications", "Selected.app")
	other := filepath.Join(home, "Applications", "Unrelated.app", "Contents", "MacOS", "Electron")
	data := filepath.Join(home, "Library", "Caches", "example")
	mkfile(t, filepath.Join(bundle, "Contents", "MacOS", "Electron"), 32)
	mkfile(t, other, 32)
	mkfile(t, filepath.Join(data, "cache"), 32)
	calls := 0
	env.RunFn = func(string, string, ...string) ([]byte, error) {
		t.Fatal("app running checks started a subprocess")
		return nil, nil
	}
	env.ProcessesFn = func(context.Context) ([]sys.ProcessIdentity, error) {
		calls++
		return []sys.ProcessIdentity{{PID: 10, Executable: other}}, nil
	}
	pl := planner(env)
	pl.Apps = []apps.App{{Name: "Selected", Path: bundle, Executable: "Electron", Leftovers: []finding.Target{{Path: data}}}}
	p, err := pl.Plan(Request{App: bundle})
	if err != nil {
		t.Fatal(err)
	}
	if calls != 1 {
		t.Fatalf("process inventories per review: %d", calls)
	}
	for _, item := range p.Items {
		if item.Blocked != "" {
			t.Fatalf("unrelated Electron blocked selected app: %s", item.Blocked)
		}
	}
	if p.Items[len(p.Items)-1].Path != bundle {
		t.Fatal("bundle must remain available until its data is processed")
	}
	// It starts after review; execution checks again, including data-only reset.
	env.ProcessesFn = func(context.Context) ([]sys.ProcessIdentity, error) {
		return []sys.ProcessIdentity{{PID: 11, Executable: filepath.Join(bundle, "Contents", "MacOS", "Electron")}}, nil
	}
	p.Approved = true
	res, err := executor(env).Execute(context.Background(), p, nil)
	if err != nil || res.Refused != 2 || res.Done != 0 || !exists(data) || !exists(bundle) {
		t.Fatalf("late launch: %+v %v", res, err)
	}
}

func TestAppRunningChecksAliasesUnavailableInventoryAndReplacedBundle(t *testing.T) {
	env, home := sandboxEnv(t)
	bundle := filepath.Join(home, "Applications", "Selected.app")
	mkfile(t, filepath.Join(bundle, "Contents", "MacOS", "shared"), 32)
	alias := filepath.Join(home, "Alias.app")
	if err := os.Symlink(bundle, alias); err != nil {
		t.Fatal(err)
	}
	pl := planner(env)
	pl.Apps = []apps.App{{Name: "Selected", Path: bundle}}
	env.ProcessesFn = func(context.Context) ([]sys.ProcessIdentity, error) {
		return []sys.ProcessIdentity{{PID: 11, Executable: filepath.Join(alias, "Contents", "MacOS", "shared")}}, nil
	}
	p, err := pl.Plan(Request{App: bundle})
	if err != nil || !strings.Contains(p.Items[0].Blocked, "Quit Selected") {
		t.Fatalf("alias: %+v %v", p, err)
	}
	env.ProcessesFn = func(context.Context) ([]sys.ProcessIdentity, error) { return nil, errors.New("unavailable") }
	p, err = pl.Plan(Request{App: bundle})
	if err != nil || !strings.Contains(p.Items[0].Blocked, "could not check") {
		t.Fatalf("unavailable inventory: %+v %v", p, err)
	}
	env.ProcessesFn = nil
	p, err = pl.Plan(Request{App: bundle})
	if err != nil {
		t.Fatal(err)
	}
	p.Approved = true
	if err := os.Rename(bundle, bundle+"-old"); err != nil {
		t.Fatal(err)
	}
	mkfile(t, filepath.Join(bundle, "Contents", "MacOS", "shared"), 32)
	res, err := executor(env).Execute(context.Background(), p, nil)
	if err != nil || res.Refused != 1 || !exists(bundle) {
		t.Fatalf("replaced bundle: %+v %v", res, err)
	}
}

func TestPortableAppPlanKeepsExistingProcessGuard(t *testing.T) {
	env, home := sandboxEnv(t)
	env.GOOS = "linux"
	bundle := filepath.Join(home, "Applications", "Example.app")
	mkfile(t, filepath.Join(bundle, "Contents", "MacOS", "Example"), 32)
	env.ProcessesFn = func(context.Context) ([]sys.ProcessIdentity, error) {
		t.Fatal("portable app plan called macOS process reader")
		return nil, nil
	}
	env.RunFn = func(_ string, name string, _ ...string) ([]byte, error) {
		if name == "pgrep" {
			return []byte("12\n"), nil
		}
		return nil, errors.New("unavailable")
	}
	pl := planner(env)
	pl.Apps = []apps.App{{Name: "Example", Path: bundle, Executable: "Example"}}
	p, err := pl.Plan(Request{App: bundle})
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(p.Items[0].Blocked, "Quit Example") {
		t.Fatalf("portable running guard changed: %+v", p.Items[0])
	}
}
