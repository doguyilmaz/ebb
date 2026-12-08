package clean

import (
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestKnownEditorDataPlansExactTrashAndKeepsSharedData(t *testing.T) {
	env, home := sandboxEnv(t)
	bundle := filepath.Join(home, "Applications", "Renamed Editor.app")
	plist := filepath.Join(bundle, "Contents", "Info.plist")
	mkfile(t, plist, 0)
	doc := `<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.microsoft.VSCode</string><key>CFBundleName</key><string>Renamed Editor</string></dict></plist>`
	if err := os.WriteFile(plist, []byte(doc), 0o644); err != nil {
		t.Fatal(err)
	}
	for _, rel := range []string{"Library/Application Support/Code/User/settings.json", ".vscode/extensions/data", ".vscode-shared/data", ".vscode-project/keep"} {
		mkfile(t, filepath.Join(home, rel), 10)
	}
	env.RunFn = func(_ string, name string, args ...string) ([]byte, error) {
		if name == "plutil" {
			return exec.Command(name, args...).Output()
		}
		return nil, sys.ErrSandbox
	}
	pl := planner(env)
	pl.Tree = scanTree(t, home)
	var complete bool
	pl.Apps, complete = (apps.Source{Env: env, Tree: pl.Tree}).Installed(context.Background())
	if !complete || len(pl.Apps) != 1 {
		t.Fatalf("fixture inventory: complete=%v count=%d", complete, len(pl.Apps))
	}
	selected := []string{filepath.Join(home, "Library/Application Support/Code"), filepath.Join(home, ".vscode/extensions"), filepath.Join(home, ".vscode-shared")}
	plan, err := pl.Plan(Request{App: bundle, AppPaths: &selected})
	if err != nil || len(plan.Items) != 3 || !plan.NeedsApproval {
		t.Fatalf("known-data plan: %+v %v", plan, err)
	}
	for _, item := range plan.Items {
		if item.Path == filepath.Join(home, ".vscode-shared") {
			if item.Action.Kind != "manual" {
				t.Fatal("shared editor data scheduled for removal")
			}
		} else if item.Action.Kind != "trash" || item.Blocked != "" {
			t.Fatalf("exact user data should be reviewed for Trash: %+v", item)
		}
	}
	outside := []string{filepath.Join(home, ".vscode-project")}
	if _, err := pl.Plan(Request{App: bundle, AppPaths: &outside}); err == nil {
		t.Fatal("prefix lookalike accepted as related app data")
	}
}
