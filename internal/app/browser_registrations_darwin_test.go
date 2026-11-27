//go:build darwin && cgo

package app

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestAppInspectionReportsAllSystemBrowserRegistrationsAsKept(t *testing.T) {
	a, app, _ := inspectionApp(t)
	library, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	a.Env.(*sys.Fake).SystemBrowserLibraryDir = library
	program := filepath.Join(app, "Contents/MacOS/Notely")
	data, err := json.Marshal(map[string]string{"type": "stdio", "path": program})
	if err != nil {
		t.Fatal(err)
	}
	registrations := map[string]string{
		"Google/Chrome":                "Google Chrome",
		"Google/ChromeForTesting":      "Chrome for Testing",
		"Application Support/Chromium": "Chromium",
		"Application Support/Mozilla":  "Firefox",
		"Microsoft/Edge":               "Microsoft Edge",
	}
	expected := make(map[string]string, len(registrations))
	for relative, browser := range registrations {
		path := filepath.Join(library, relative, "NativeMessagingHosts/example.json")
		if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, data, 0600); err != nil {
			t.Fatal(err)
		}
		expected[path] = browser
	}
	id := strings.Repeat("c", 32)
	state := readyInspection(t, a, app, id)
	const reason = "This registration is shared across users and stays outside app removal."
	seen := make(map[string]bool, len(expected))
	for _, item := range state.Report.Locations {
		if browser, ok := expected[item.Path]; ok {
			host := item.NativeHost
			if item.State != "kept" || !item.Shared || item.Bytes != nil || item.Reason != reason ||
				host == nil || host.Scope != "system" || host.Historical || host.Browser != browser || host.Program != program {
				t.Fatalf("invalid system evidence: %+v", item)
			}
			seen[item.Path] = true
		}
	}
	if len(seen) != len(expected) {
		t.Fatalf("missing system browser registrations: %+v", state.Report.Locations)
	}
	for path := range expected {
		selected := []string{path}
		if _, err := a.Plan(clean.Request{App: app, AppInspection: id, AppPaths: &selected}); err == nil {
			t.Fatalf("system registration became a removal target: %q", path)
		}
	}
	selected := []string{app}
	plan, err := a.Plan(clean.Request{App: app, AppInspection: id, AppPaths: &selected})
	if err != nil || plan.AppReview == nil || len(plan.Items) != 1 || plan.Items[0].Path != app {
		t.Fatalf("app-only review changed scope: %+v %v", plan, err)
	}
	for _, row := range plan.AppReview.Outside {
		if _, ok := expected[row.Path]; ok && row.Disposition == "kept" && row.Reason == reason {
			delete(seen, row.Path)
		}
	}
	if len(seen) != 0 {
		t.Fatalf("system exclusions missing from final review: %v", seen)
	}
	for path := range expected {
		if after, err := os.ReadFile(path); err != nil || !bytes.Equal(after, data) {
			t.Fatalf("inspection or review touched %q: %v", path, err)
		}
	}
}
