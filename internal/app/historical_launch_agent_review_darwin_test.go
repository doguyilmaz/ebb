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
	for _, scenario := range []string{"undo", "loaded-after-approval", "loaded-at-execution", "label-conflict-at-execution",
		"another-copy-after-first-item", "unknown", "matching-label-in-system", "unsupported-session", "writable-file", "extended-acl"} {
		t.Run(scenario, func(t *testing.T) {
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
			env.LaunchAgentRegistrationFn = func(_ context.Context, got string) sys.LaunchAgentState {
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
			data := []byte(fmt.Sprintf(`<plist version="1.0"><dict><key>Label</key><string>%s</string><key>Program</key><string>%s</string><key>LimitLoadToSessionType</key><string>%s</string></dict></plist>`, label, program, sessionType))
			if err := os.WriteFile(plist, data, 0600); err != nil {
				t.Fatal(err)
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
				}
			}
			selection := []string{plist}
			if scenario == "another-copy-after-first-item" {
				selection = []string{cache, plist}
			}
			plan, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &selection})
			switch scenario {
			case "unknown", "matching-label-in-system", "unsupported-session", "writable-file", "extended-acl":
				if err == nil || visibleState != "kept" {
					t.Fatalf("unsafe configuration entered review: %q %+v %v", visibleState, plan, err)
				}
				return
			}
			if visibleState != "measured" || err != nil || !plan.NeedsApproval ||
				len(plan.Items) != len(selection) || plan.Items[len(selection)-1].Path != plist || plan.Items[len(selection)-1].Action.Unload {
				t.Fatalf("expected a single guarded Trash review: %q %+v %v", visibleState, plan, err)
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
