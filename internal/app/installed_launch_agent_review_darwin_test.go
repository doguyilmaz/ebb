//go:build darwin && cgo

package app

import (
	"bytes"
	"context"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestInstalledLaunchAgentReviewAtTheTrashBoundary(t *testing.T) {
	for _, scenario := range []string{"stop-confirmed", "already-inactive", "different-filename", "stop-failed", "still-registered",
		"wrong-configuration", "wrong-program", "wrong-arguments", "another-domain", "unrecognized-session",
		"late-conflict", "late-configuration-change", "failed-full-review", "successful-full-review",
		"unsupported-option", "writable-configuration"} {
		t.Run(scenario, func(t *testing.T) {
			checkInstalledLaunchAgentReview(t, scenario)
		})
	}
}

func checkInstalledLaunchAgentReview(t *testing.T, scenario string) {
	a, app, dataPath := inspectionApp(t)
	env := a.Env.(*sys.Fake)
	const label = "com.example.Notely.fixture"
	program := filepath.Join(app, "Contents", "MacOS", "Worker")
	write(t, program, 32)
	if err := os.Chmod(program, 0700); err != nil {
		t.Fatal(err)
	}
	configuration := filepath.Join(env.Home(), "Library", "LaunchAgents", label+".plist")
	if scenario == "different-filename" {
		configuration = filepath.Join(filepath.Dir(configuration), "automation-worker.plist")
	}
	if err := os.MkdirAll(filepath.Dir(configuration), 0700); err != nil {
		t.Fatal(err)
	}
	data := []byte(fmt.Sprintf(`<plist version="1.0"><dict><key>Label</key><string>%s</string><key>ProgramArguments</key><array><string>%s</string><string>--fixture-mode</string></array></dict></plist>`, label, program))
	mode := os.FileMode(0600)
	switch scenario {
	case "unsupported-option":
		data = bytes.Replace(data, []byte("</dict>"), []byte("<key>LimitLoadToSessionType</key><string>Background</string></dict>"), 1)
	case "writable-configuration":
		mode = 0660
	}
	if err := os.WriteFile(configuration, data, mode); err != nil {
		t.Fatal(err)
	}
	if err := os.Chmod(configuration, mode); err != nil {
		t.Fatal(err)
	}
	stops := 0
	env.RunFn = func(_, name string, args ...string) ([]byte, error) {
		if filepath.Base(name) == "launchctl" {
			t.Fatal("launchctl bypassed the bounded runner")
		}
		return nil, sys.ErrSandbox
	}
	account := strconv.Itoa(os.Getuid())
	target := "gui/" + account + "/" + label
	registered := scenario != "already-inactive"
	env.LaunchctlFn = func(_ context.Context, args ...string) (string, string, int, error) {
		prefix := "Could not find service " + strconv.Quote(label) + " in domain for "
		switch {
		case slices.Equal(args, []string{"manageruid"}):
			return account + "\n", "", 0, nil
		case slices.Equal(args, []string{"managername"}):
			if scenario == "unrecognized-session" {
				return "Background\n", "", 0, nil
			}
			return "Aqua\n", "", 0, nil
		case slices.Equal(args, []string{"list", label}):
			if registered {
				argument := "--fixture-mode"
				if scenario == "wrong-arguments" {
					argument = "--other-mode"
				}
				return fmt.Sprintf("{\n\t\"Label\" = %q;\n\t\"Program\" = %q;\n\t\"ProgramArguments\" = (\n\t\t%q;\n\t\t%q;\n\t);\n};\n", label, program, program, argument), "", 0, nil
			}
			return "", prefix + "port\n", 113, nil
		case slices.Equal(args, []string{"print", "user/" + account + "/" + label}):
			if scenario == "another-domain" {
				return "{}\n", "", 0, nil
			}
			return "", "Bad request.\n" + prefix + "uid: " + account + "\n", 113, nil
		case slices.Equal(args, []string{"print", "system/" + label}):
			return "", "Bad request.\n" + prefix + "system\n", 113, nil
		case slices.Equal(args, []string{"print", target}):
			if !registered {
				return "", "Bad request.\n" + prefix + "user gui: " + account + "\n", 113, nil
			}
			path, err := filepath.EvalSymlinks(configuration)
			if err != nil {
				t.Fatal(err)
			}
			executable := program
			switch scenario {
			case "wrong-configuration":
				path += ".earlier"
			case "wrong-program":
				executable += "-old"
			}
			return fmt.Sprintf("%s = {\n\tactive count = 0\n\tpath = %s\n\ttype = LaunchAgent\n\tstate = not running\n\n\tprogram = %s\n}\n", target, path, executable), "", 0, nil
		case slices.Equal(args, []string{"bootout", target}):
			stops++
			switch scenario {
			case "stop-failed", "failed-full-review":
				return "", "fixture refused the service stop\n", 5, nil
			case "still-registered":
			case "late-configuration-change":
				registered = false
				if err := os.WriteFile(configuration, append(bytes.Clone(data), '\n'), 0600); err != nil {
					t.Fatal(err)
				}
			default:
				registered = false
			}
			return "", "", 0, nil
		default:
			t.Fatalf("unexpected launchctl command: %q", args)
			return "", "", -1, nil
		}
	}
	id := strings.Repeat("7", 32)
	report := readyInspection(t, a, app, id).Report
	if scenario == "different-filename" && !slices.ContainsFunc(report.Locations, func(item apps.InspectedLocation) bool {
		return item.Path == configuration && item.State == "measured" && item.Relation == "launch-agent-reference" &&
			item.LaunchAgent != nil && item.LaunchAgent.Match == "verified"
	}) {
		t.Fatalf("the checked program did not connect the service file to the app: %+v", report.Locations)
	}
	selection := []string{configuration}
	full := strings.HasSuffix(scenario, "-full-review")
	if full {
		selection = []string{app, dataPath, configuration}
	}
	p, err := a.Plan(clean.Request{App: app, AppInspection: id, AppPaths: &selection})
	if scenario == "unsupported-option" || scenario == "writable-configuration" {
		for _, item := range report.Locations {
			if item.Path == configuration && item.State == "kept" && item.KeptBecause != "" && err != nil && stops == 0 {
				return
			}
		}
		t.Fatalf("unsafe configuration did not stay kept: %+v %v", report.Locations, err)
	}
	if err != nil {
		t.Fatal(err)
	}
	if len(p.Items) != len(selection) {
		t.Fatalf("expected an item for each selected path: %+v", p.Items)
	}
	if item := p.Items[0]; item.Path != configuration || item.AppContext == nil ||
		item.AppContext.ServiceLabel != label || item.AppContext.Program != program || !item.Action.Unload ||
		!slices.Contains(item.Warnings, "Stops the matching service if registered. Undo restores only the file.") {
		t.Fatalf("review lost the helper identity or effects: %+v", item)
	}
	if _, err := a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(context.Background(), p.ID, func(event clean.Event) {
		if scenario == "late-conflict" && event.State == "running" && event.Path == configuration {
			if err := os.WriteFile(filepath.Join(filepath.Dir(configuration), "another.plist"), data, 0600); err != nil {
				t.Fatal(err)
			}
		}
	})
	if err != nil || len(result.Ops) != len(selection) || result.Ops[0].Path != configuration {
		t.Fatalf("review did not process the helper first: %+v %v", result, err)
	}
	if recorded := result.Ops[0].AppContext; recorded == nil || *recorded != *p.Items[0].AppContext {
		t.Fatalf("operation lost the reviewed helper identity: %+v", recorded)
	}
	switch scenario {
	case "stop-confirmed", "already-inactive", "successful-full-review", "different-filename":
		wantStops := 1
		if scenario == "already-inactive" {
			wantStops = 0
		}
		if result.Done != len(selection) || stops != wantStops || result.Ops[0].TrashURL == "" {
			t.Fatalf("verified Trash failed: stops=%d result=%+v", stops, result)
		}
		for _, op := range result.Ops {
			if err := a.Undo(op.ID); err != nil {
				t.Fatal(err)
			}
		}
	default:
		if result.Refused != len(selection) || result.Ops[0].TrashURL != "" || result.Done != 0 {
			t.Fatalf("unsafe removal: %+v", result)
		}
		mayHaveStopped := scenario == "stop-failed" || scenario == "failed-full-review" || scenario == "still-registered" || scenario == "late-configuration-change"
		if (stops == 1) != mayHaveStopped || strings.Contains(result.Ops[0].Error, "may have stopped") != mayHaveStopped {
			t.Fatalf("unexpected service changes or receipt: stops=%d result=%+v", stops, result)
		}
	}
	if scenario == "late-configuration-change" {
		data = append(data, '\n')
	}
	after, err := os.ReadFile(configuration)
	if err != nil || !bytes.Equal(data, after) {
		t.Fatalf("review did not preserve or restore the file: %v", err)
	}
	for _, path := range []string{app, dataPath} {
		if _, err := os.Stat(path); err != nil {
			t.Fatal(err)
		}
	}
}
