//go:build darwin && cgo

package app

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestHistoricalLaunchAgentReviewUsesCurrentRegistrationAtTheTrashBoundary(t *testing.T) {
	scenarios := []string{"undo", "loaded-after-approval", "loaded-at-execution", "label-conflict-at-execution",
		"another-copy-after-first-item", "unknown", "matching-label-in-system", "unsupported-session", "writable-file", "extended-acl"}
	for _, scenario := range scenarios {
		scenarios = append(scenarios, "binary-"+scenario)
	}
	scenarios = append(scenarios, "binary-duplicate-key", "binary-unsupported-option", "binary-replaced-at-execution",
		"binary-new-after-removal", "binary-ambiguous-label-at-execution")
	for _, name := range scenarios {
		t.Run(name, func(t *testing.T) {
			scenario, binary := strings.CutPrefix(name, "binary-")
			a, path, _ := inspectionApp(t)
			ctx := context.Background()
			env := a.Env.(*sys.Fake)
			env.ApplicationLocationsFn = func(context.Context, string) ([]string, error) { return nil, nil }
			const label = "com.example.Notely.fixture"
			state := sys.LaunchAgentNotRegistered
			if scenario == "unknown" {
				state = sys.LaunchAgentUnknown
			} else if scenario == "matching-label-in-system" {
				state = sys.LaunchAgentRegistered
			}
			registrationReads := 0
			env.LaunchAgentRegistrationFn = func(_ context.Context, got string) sys.LaunchAgentState {
				registrationReads++
				if got != label {
					t.Errorf("wrong service queried: %q", got)
					return sys.LaunchAgentUnknown
				}
				return state
			}
			var writes []string
			env.RunFn = func(_, name string, args ...string) ([]byte, error) {
				writes = append(writes, name+" "+strings.Join(args, " "))
				return nil, sys.ErrSandbox
			}
			local := filepath.Join(env.Home(), "Library", "LaunchAgents")
			cache := filepath.Join(env.Home(), "Library", "Caches", "com.example.Notely")
			program := filepath.Join(path, "Contents", "MacOS", "Helper")
			trash := filepath.Join(env.Home(), ".Trash")
			for _, dir := range []string{local, filepath.Dir(program), trash} {
				if err := os.MkdirAll(dir, 0700); err != nil {
					t.Fatal(err)
				}
			}
			if err := os.WriteFile(program, []byte("owned fixture"), 0700); err != nil {
				t.Fatal(err)
			}
			if scenario == "another-copy-after-first-item" {
				if err := os.MkdirAll(cache, 0700); err != nil {
					t.Fatal(err)
				}
				if err := os.WriteFile(filepath.Join(cache, "owned"), []byte("cache fixture"), 0600); err != nil {
					t.Fatal(err)
				}
			}
			plist := filepath.Join(local, "worker.plist")
			sessionType := "Aqua"
			if scenario == "unsupported-session" {
				sessionType = "Background"
			}
			fields := fmt.Sprintf("<key>Label</key><string>%s</string><key>Program</key><string>%s</string><key>LimitLoadToSessionType</key><string>%s</string>", label, program, sessionType)
			if binary {
				fields += fmt.Sprintf("<key>ProgramArguments</key><array><string>%s</string><string>--owned-fixture</string></array>", program)
			}
			if scenario == "duplicate-key" {
				fields += fmt.Sprintf("<key>Other</key><string>%s</string>", label)
			}
			if scenario == "unsupported-option" {
				fields += "<key>LimitLoadFromSessionType</key><string>Aqua</string>"
			}
			data := writeHistoricalLaunchAgentFixture(t, plist, fields, binary, scenario == "duplicate-key")
			if scenario == "new-after-removal" {
				if err := os.Remove(plist); err != nil {
					t.Fatal(err)
				}
			}
			if scenario == "writable-file" {
				if err := os.Chmod(plist, 0660); err != nil {
					t.Fatal(err)
				}
			}
			if scenario == "extended-acl" {
				if result, err := exec.Command("/bin/chmod", "+a", "everyone allow write", plist).CombinedOutput(); err != nil {
					t.Fatalf("could not prepare owned ACL fixture: %s (%v)", result, err)
				}
			}
			session := strings.Repeat("5", 32)
			startPresence(t, a, session)
			if err := os.Rename(path, filepath.Join(trash, filepath.Base(path))); err != nil {
				t.Fatal(err)
			}
			if scenario == "new-after-removal" {
				if err := os.WriteFile(plist, data, 0600); err != nil {
					t.Fatal(err)
				}
			}
			presence, err := a.RefreshAppPresence(ctx, session)
			if err != nil || len(presence.Candidates) != 1 {
				t.Fatalf("absent fixture: %+v %v", presence, err)
			}
			id := strings.Repeat("c", 32)
			report := readyAbsentInspection(t, a, api.AppPresenceSelection{Session: session, Candidate: presence.Candidates[0].ID}, id).Report
			var visibleState string
			for _, location := range report.Locations {
				if location.Path == plist {
					visibleState = location.State
					if location.State == "measured" && (location.LaunchAgent == nil || location.LaunchAgent.Match != "verified-earlier" ||
						location.LaunchAgent.ObservedAt == "" || location.LaunchAgent.Registration != "not-registered") {
						t.Fatalf("review lacked historical or live service evidence: %+v", location.LaunchAgent)
					}
				}
			}
			selection := []string{plist}
			if scenario == "another-copy-after-first-item" {
				selection = []string{cache, plist}
			}
			plan, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &selection})
			switch scenario {
			case "unknown", "matching-label-in-system", "unsupported-session", "writable-file", "extended-acl",
				"duplicate-key", "unsupported-option", "new-after-removal":
				if err == nil || visibleState != "kept" {
					t.Fatalf("unsafe configuration entered review: %q %+v %v", visibleState, plan, err)
				}
				if scenario == "duplicate-key" && (report.Complete || registrationReads != 0) {
					t.Fatal("an ambiguous dictionary was treated as complete label coverage")
				}
				return
			}
			if visibleState != "measured" || err != nil || !plan.NeedsApproval ||
				len(plan.Items) != len(selection) || plan.Items[len(selection)-1].Path != plist || plan.Items[len(selection)-1].Action.Unload {
				t.Fatalf("expected a single guarded Trash review: %q %+v %v", visibleState, plan, err)
			}
			item := plan.Items[len(selection)-1]
			if item.AppContext == nil || item.AppContext.ServiceLabel != label || item.AppContext.Program != program ||
				len(item.Warnings) == 0 || item.Warnings[0] != "This file moves to Trash only if the service is still unregistered." {
				t.Fatalf("review lost the earlier helper identity or its registration requirement: %+v", item)
			}
			if _, err = a.Execute(ctx, plan.ID, nil); !errors.Is(err, clean.ErrNeedsApproval) {
				t.Fatalf("explicit approval was not enforced: %v", err)
			}
			if _, err = a.Approve(plan.ID); err != nil {
				t.Fatal(err)
			}
			if scenario == "loaded-after-approval" {
				state = sys.LaunchAgentRegistered
			}
			result, err := a.Execute(ctx, plan.ID, func(event clean.Event) {
				if event.State != "running" || event.Path != plist {
					return
				}
				switch scenario {
				case "loaded-at-execution":
					state = sys.LaunchAgentRegistered
				case "label-conflict-at-execution":
					if err := os.WriteFile(filepath.Join(local, "competing.plist"), data, 0600); err != nil {
						t.Fatal(err)
					}
				case "ambiguous-label-at-execution":
					ambiguous := fmt.Sprintf("<key>Label</key><string>com.example.different</string><key>Other</key><string>%s</string><key>Program</key><string>%s</string>", label, program)
					writeHistoricalLaunchAgentFixture(t, filepath.Join(local, "ambiguous.plist"), ambiguous, true, true)
				case "replaced-at-execution":
					replacement := filepath.Join(local, "replacement.tmp")
					if err := os.WriteFile(replacement, data, 0600); err != nil {
						t.Fatal(err)
					}
					if err := os.Rename(replacement, plist); err != nil {
						t.Fatal(err)
					}
				case "another-copy-after-first-item":
					newCopy := filepath.Join(filepath.Dir(path), "Other Notely.app", "Contents")
					if err := os.MkdirAll(newCopy, 0700); err != nil {
						t.Fatal(err)
					}
					meta, err := os.ReadFile(filepath.Join(trash, filepath.Base(path), "Contents", "Info.plist"))
					if err != nil {
						t.Fatal(err)
					}
					if err := os.WriteFile(filepath.Join(newCopy, "Info.plist"), meta, 0600); err != nil {
						t.Fatal(err)
					}
				}
			})
			if scenario == "undo" {
				if err != nil || result.Done != 1 || len(result.Ops) != 1 || result.Ops[0].TrashURL == "" {
					t.Fatalf("Trash failed: %+v %v", result, err)
				}
				if err := a.Undo(result.Ops[0].ID); err != nil {
					t.Fatal(err)
				}
			} else if scenario == "another-copy-after-first-item" {
				if err != nil || result.Done != 1 || result.Refused != 1 || len(result.Ops) != 2 || result.Ops[0].Path != cache {
					t.Fatalf("appearance of another app copy should keep only the subsequent service file: %+v %v", result, err)
				}
				if err := a.Undo(result.Ops[0].ID); err != nil {
					t.Fatal(err)
				}
			} else if result.Done != 0 || (err == nil && result.Refused != 1) {
				t.Fatalf("unsafe removal: %+v %v", result, err)
			}
			if got, err := os.ReadFile(plist); err != nil || !bytes.Equal(data, got) || len(writes) != 0 {
				t.Fatalf("configuration or launchd changed: %v; calls=%v", err, writes)
			}
		})
	}
}

func writeHistoricalLaunchAgentFixture(t *testing.T, path, fields string, binary, duplicateKey bool) []byte {
	t.Helper()
	data := []byte(`<plist version="1.0"><dict>` + fields + `</dict></plist>`)
	if err := os.WriteFile(path, data, 0600); err != nil {
		t.Fatal(err)
	}
	if !binary {
		return data
	}
	if result, err := exec.Command("/usr/bin/plutil", "-convert", "binary1", path).CombinedOutput(); err != nil {
		t.Fatalf("could not prepare owned binary fixture: %s (%v)", result, err)
	}
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if duplicateKey {
		if bytes.Count(data, []byte("Other")) != 1 {
			t.Fatal("missing owned fixture's distinct key")
		}
		data = bytes.Replace(data, []byte("Other"), []byte("Label"), 1)
		if err := os.WriteFile(path, data, 0600); err != nil {
			t.Fatal(err)
		}
	}
	return data
}
