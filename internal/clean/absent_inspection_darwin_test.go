//go:build darwin && cgo

package clean

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func absentDataPlan(t *testing.T) (*sys.Fake, *Plan, string, []string) {
	t.Helper()
	env, home := sandboxEnv(t)
	env.ApplicationLocationsFn = func(context.Context, string) ([]string, error) { return []string{}, nil }
	app := filepath.Join(home, "Applications/Studio.app")
	if err := os.MkdirAll(filepath.Join(app, "Contents"), 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(app, "Contents/Info.plist"), []byte(`<plist><dict><key>CFBundleIdentifier</key><string>org.example.Studio</string><key>CFBundleName</key><string>Studio</string></dict></plist>`), 0o600); err != nil {
		t.Fatal(err)
	}
	source := apps.CatalogueSource{Directories: []string{filepath.Dir(app)}}
	before, err := source.Read(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	observation, err := before.ObservePresence()
	if err != nil {
		t.Fatal(err)
	}
	trash := filepath.Join(home, ".Trash")
	if err := os.Mkdir(trash, 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(app, filepath.Join(trash, "Studio.app")); err != nil {
		t.Fatal(err)
	}
	paths := []string{filepath.Join(home, "Library/Preferences/org.example.Studio.plist"), filepath.Join(home, "Library/Caches/org.example.Studio")}
	mkfile(t, paths[0], 512)
	mkfile(t, filepath.Join(paths[1], "cached"), 2048)
	if err := os.WriteFile(paths[0], bytes.Repeat([]byte{0x31}, 512), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(paths[1], "cached"), bytes.Repeat([]byte{0x75}, 2048), 0o600); err != nil {
		t.Fatal(err)
	}
	absent, catalogue, err := observation.VerifyAbsent(context.Background(), env)
	if err != nil {
		t.Fatal(err)
	}
	inspection, err := apps.InspectAbsentApplication(context.Background(), apps.InspectionOptions{Home: home, Threads: 2}, absent, catalogue, nil)
	if err != nil {
		t.Fatal(err)
	}
	selected, scopes, err := inspection.Selection(paths)
	if err != nil {
		t.Fatal(err)
	}
	pl := planner(env)
	pl.Apps = []apps.App{selected}
	pl.InspectionTrees = scopes
	plan, err := pl.PlanContext(context.Background(), Request{App: app, AppPaths: &paths, Source: "native-leftovers"})
	if err != nil || !plan.NeedsApproval || len(plan.Items) != 2 {
		t.Fatalf("absent data plan: %+v %v", plan, err)
	}
	for _, item := range plan.Items {
		if item.Path == app || item.Blocked != "" || item.Action.Kind != "trash" {
			t.Fatalf("ineligible absent item: %+v", item)
		}
	}
	return env, plan, app, paths
}

func TestAbsentInspectionApprovedTrashUndoAndPerItemProcessChecks(t *testing.T) {
	env, plan, app, paths := absentDataPlan(t)
	ex := executor(env)
	if _, err := ex.Execute(context.Background(), plan, nil); !errors.Is(err, ErrNeedsApproval) {
		t.Fatal("approval bypass", err)
	}
	queries, processReads := 0, 0
	env.ApplicationLocationsFn = func(context.Context, string) ([]string, error) { queries++; return []string{}, nil }
	env.ProcessesFn = func(context.Context) ([]sys.ProcessIdentity, error) {
		processReads++
		return []sys.ProcessIdentity{}, nil
	}
	plan.Approved = true
	result, err := ex.Execute(context.Background(), plan, nil)
	if err != nil || result.Done != 2 || queries != 1 || processReads != 2 {
		t.Fatalf("execute/owned query reuse: %+v %v (%d queries/%d process reads)", result, err, queries, processReads)
	}
	for _, path := range paths {
		if exists(path) {
			t.Fatal("selected data remained", path)
		}
	}
	if exists(app) || !exists(filepath.Join(env.Home(), ".Trash/Studio.app")) {
		t.Fatal("data cleanup changed the absent/trashed bundle")
	}
	for _, op := range result.Ops {
		if err := Undo(env, ex.Log, op.ID); err != nil {
			t.Fatal(err)
		}
	}
	if info, err := os.Stat(paths[0]); err != nil || info.Size() != 512 {
		t.Fatal("preference undo failed", err)
	}
	if info, err := os.Stat(filepath.Join(paths[1], "cached")); err != nil || info.Size() != 2048 {
		t.Fatal("cache undo failed", err)
	}
	if data, err := os.ReadFile(paths[0]); err != nil || !bytes.Equal(data, bytes.Repeat([]byte{0x31}, 512)) {
		t.Fatal("preference bytes changed on Undo", err)
	}
	if data, err := os.ReadFile(filepath.Join(paths[1], "cached")); err != nil || !bytes.Equal(data, bytes.Repeat([]byte{0x75}, 2048)) {
		t.Fatal("cache bytes changed on Undo", err)
	}
}

func TestAbsentInspectionReinstallAndMidBatchLaunchRefuseRemainingData(t *testing.T) {
	for _, kind := range []string{"reinstall", "known-copy", "mid-batch-launch"} {
		t.Run(kind, func(t *testing.T) {
			env, plan, app, paths := absentDataPlan(t)
			plan.Approved = true
			ex := executor(env)
			switch kind {
			case "reinstall":
				if err := os.Mkdir(app, 0o700); err != nil {
					t.Fatal(err)
				}
			case "known-copy":
				other := filepath.Join(t.TempDir(), "Studio.app")
				if err := os.Mkdir(other, 0o700); err != nil {
					t.Fatal(err)
				}
				env.ApplicationLocationsFn = func(context.Context, string) ([]string, error) { return []string{other}, nil }
			}
			result, err := ex.Execute(context.Background(), plan, func(event Event) {
				if kind == "mid-batch-launch" && event.State == "done" {
					env.ProcessesFn = func(context.Context) ([]sys.ProcessIdentity, error) {
						return []sys.ProcessIdentity{{Executable: filepath.Join(env.Home(), ".Trash/Studio.app/Contents/MacOS/Studio")}}, nil
					}
				}
			})
			if err != nil {
				t.Fatal(err)
			}
			if kind == "mid-batch-launch" {
				if result.Done != 1 || result.Refused != 1 {
					t.Fatalf("late launch not stopped: %+v", result)
				}
			} else {
				if result.Done != 0 || result.Refused != 2 {
					t.Fatalf("present app data removed: %+v", result)
				}
				for _, path := range paths {
					if !exists(path) {
						t.Fatal("refused data missing", path)
					}
				}
			}
		})
	}
}
