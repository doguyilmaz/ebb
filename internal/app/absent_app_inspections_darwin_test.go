//go:build darwin && cgo

package app

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"syscall"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func absentInspectionApp(t *testing.T) (*App, string, string, api.AppPresenceSelection) {
	t.Helper()
	a, path, data := inspectionApp(t)
	a.Env.(*sys.Fake).ApplicationLocationsFn = func(context.Context, string) ([]string, error) { return []string{}, nil }
	if err := os.WriteFile(data, bytes.Repeat([]byte{0x67}, 512), 0o600); err != nil {
		t.Fatal(err)
	}
	id := strings.Repeat("3", 32)
	startPresence(t, a, id)
	trash := filepath.Join(a.Env.Home(), ".Trash")
	if err := os.MkdirAll(trash, 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(path, filepath.Join(trash, filepath.Base(path))); err != nil {
		t.Fatal(err)
	}
	state, err := a.RefreshAppPresence(context.Background(), id)
	if err != nil || len(state.Candidates) != 1 {
		t.Fatalf("absent fixture: %+v %v", state, err)
	}
	return a, path, data, api.AppPresenceSelection{Session: id, Candidate: state.Candidates[0].ID}
}

func readyAbsentInspection(t *testing.T, a *App, selection api.AppPresenceSelection, id string) api.AppInspectionState {
	t.Helper()
	state, err := a.StartAppInspection(api.AppInspectionRequest{ID: id, Presence: &selection}, nil, nil)
	if err != nil || state.State != "running" {
		t.Fatalf("start absent: %+v %v", state, err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	state, err = a.AppInspection(ctx, id, true)
	if err != nil || state.State != "ready" || state.Report == nil || !state.Report.ApplicationMissing {
		t.Fatalf("ready absent: %+v %v", state, err)
	}
	for _, location := range state.Report.Locations {
		if location.Role == "application" {
			t.Fatal("missing bundle became removal item")
		}
	}
	return state
}

func TestAbsentInspectionDistinguishesPreviouslyVerifiedLaunchAgentFromPathHints(t *testing.T) {
	a, path, _ := inspectionApp(t)
	env := a.Env.(*sys.Fake)
	env.ApplicationLocationsFn = func(context.Context, string) ([]string, error) { return nil, nil }
	local := filepath.Join(env.Home(), "Library", "LaunchAgents")
	shared := filepath.Join(env.Home(), "SharedLaunchAgents")
	for _, dir := range []string{local, shared} {
		if err := os.MkdirAll(dir, 0700); err != nil {
			t.Fatal(err)
		}
	}
	var err error
	env.SharedLaunchAgentsDir, err = filepath.EvalSymlinks(shared)
	if err != nil {
		t.Fatal(err)
	}
	program := filepath.Join(path, "Contents", "MacOS", "Observer")
	if err := os.MkdirAll(filepath.Dir(program), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(program, []byte("owned executable fixture"), 0700); err != nil {
		t.Fatal(err)
	}
	writeAgent := func(dir, name, label string) string {
		t.Helper()
		file := filepath.Join(dir, name+".plist")
		data := fmt.Sprintf(`<plist version="1.0"><dict><key>Label</key><string>%s</string><key>Program</key><string>%s</string></dict></plist>`, label, program)
		if err := os.WriteFile(file, []byte(data), 0600); err != nil {
			t.Fatal(err)
		}
		return file
	}
	const namespace = "com.example.Notely"
	same := writeAgent(local, "worker", namespace+".worker")
	replaced := writeAgent(local, "replacement", namespace+".replacement")
	conflicted := writeAgent(local, "duplicate", namespace+".duplicate")
	writeAgent(shared, "competing", namespace+".duplicate")
	session := strings.Repeat("5", 32)
	startPresence(t, a, session)
	trash := filepath.Join(env.Home(), ".Trash")
	if err := os.MkdirAll(trash, 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(path, filepath.Join(trash, filepath.Base(path))); err != nil {
		t.Fatal(err)
	}
	writeAgent(local, ".replacement-new", namespace+".replacement")
	if err := os.Rename(filepath.Join(local, ".replacement-new.plist"), replaced); err != nil {
		t.Fatal(err)
	}
	late := writeAgent(local, "late", namespace+".late")
	state, err := a.RefreshAppPresence(context.Background(), session)
	if err != nil || len(state.Candidates) != 1 {
		t.Fatalf("missing observation: %+v %v", state, err)
	}
	// A quiet refresh after removal still has to retain the earlier observation.
	state, err = a.RefreshAppPresence(context.Background(), session)
	if err != nil || len(state.Candidates) != 1 {
		t.Fatalf("missing observation after refresh: %+v %v", state, err)
	}
	id := strings.Repeat("d", 32)
	inspection := readyAbsentInspection(t, a, api.AppPresenceSelection{Session: session, Candidate: state.Candidates[0].ID}, id)
	for file, match := range map[string]string{same: "verified-earlier", replaced: "earlier-path", conflicted: "earlier-path", late: "earlier-path"} {
		found := false
		for _, item := range inspection.Report.Locations {
			if item.Path != file {
				continue
			}
			found = true
			if item.State != "kept" || item.LaunchAgent == nil || item.LaunchAgent.Match != match {
				t.Errorf("%s: state %q, evidence %+v, expected %s", filepath.Base(file), item.State, item.LaunchAgent, match)
			}
		}
		if !found {
			t.Errorf("missing %s", filepath.Base(file))
		}
	}
	selection := []string{same}
	if plan, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &selection}); err == nil {
		t.Fatalf("historical file was admitted before a current registration check: %+v", plan)
	}
}

func TestAbsentAppInspectionFacadeRequiresFreshReviewApprovalAndExactUndo(t *testing.T) {
	a, path, data, selection := absentInspectionApp(t)
	id := strings.Repeat("a", 32)
	state := readyAbsentInspection(t, a, selection, id)
	info, err := os.Stat(data)
	if err != nil {
		t.Fatal(err)
	}
	allocated := uint64(info.Sys().(*syscall.Stat_t).Blocks) * 512
	if state.Path != path || len(state.Report.Locations) != 1 || state.Report.Locations[0].Path != data || state.Report.Locations[0].State != "measured" || state.Report.Locations[0].Bytes == nil || *state.Report.Locations[0].Bytes != allocated {
		t.Fatalf("wrong fresh report: path=%s locations=%+v", state.Path, state.Report.Locations)
	}
	paths := []string{data}
	plan, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths, Source: "native-apps"})
	if err != nil || !plan.NeedsApproval || len(plan.Items) != 1 {
		t.Fatalf("absent plan: %+v %v", plan, err)
	}
	if _, err := a.Execute(context.Background(), plan.ID, nil); !errors.Is(err, clean.ErrNeedsApproval) {
		t.Fatalf("approval bypass: %v", err)
	}
	if _, err := a.Approve(plan.ID); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(context.Background(), plan.ID, nil)
	if err != nil || result.Done != 1 || len(result.Ops) != 1 {
		t.Fatalf("absent execute: %+v %v", result, err)
	}
	if err := a.Undo(result.Ops[0].ID); err != nil {
		t.Fatal(err)
	}
	if actual, err := os.ReadFile(data); err != nil || !bytes.Equal(actual, bytes.Repeat([]byte{0x67}, 512)) {
		t.Fatal("absent data Undo changed bytes", err)
	}
	if _, err := os.Stat(filepath.Join(a.Env.Home(), ".Trash", filepath.Base(path))); err != nil {
		t.Fatal("original trashed app changed", err)
	}
	if _, err := a.Last(); !errors.Is(err, ErrNeverScanned) {
		t.Fatalf("private review invented global scan: %v", err)
	}
}

func TestAbsentAppInspectionOwnerRetiresSettledReviewAndPendingPlan(t *testing.T) {
	for _, mode := range []string{"stop", "dismiss", "config", "return", "partial"} {
		t.Run(mode, func(t *testing.T) {
			a, path, data, selection := absentInspectionApp(t)
			id := strings.Repeat("b", 32)
			readyAbsentInspection(t, a, selection, id)
			paths := []string{data}
			plan, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths})
			if err != nil {
				t.Fatal(err)
			}
			if _, err := a.Approve(plan.ID); err != nil {
				t.Fatal(err)
			}
			switch mode {
			case "stop":
				err = a.StopAppPresence(selection.Session)
			case "dismiss":
				_, err = a.DismissAppPresence(selection.Session, selection.Candidate)
			case "config":
				settings := a.Settings()
				settings.Protect = append(settings.Protect, data)
				_, err = a.SaveSettings(settings)
			case "return":
				err = os.Rename(filepath.Join(a.Env.Home(), ".Trash", filepath.Base(path)), path)
				if err == nil {
					_, err = a.RefreshAppPresence(context.Background(), selection.Session)
				}
			case "partial":
				err = os.Mkdir(filepath.Join(filepath.Dir(path), "Broken.app"), 0o700)
				if err == nil {
					_, err = a.RefreshAppPresence(context.Background(), selection.Session)
				}
			}
			if err != nil {
				t.Fatal(err)
			}
			if _, err := a.AppInspection(context.Background(), id, false); !errors.Is(err, ErrNoAppInspection) {
				t.Fatalf("retired owner report remains usable: %v", err)
			}
			if result, err := a.Execute(context.Background(), plan.ID, nil); err == nil || result.Done != 0 {
				t.Fatalf("retired owner executed: %+v %v", result, err)
			}
			if actual, err := os.ReadFile(data); err != nil || !bytes.Equal(actual, bytes.Repeat([]byte{0x67}, 512)) {
				t.Fatal("retired owner changed data", err)
			}
			a.mu.Lock()
			kept := a.plans[plan.ID].appInspection != nil
			a.mu.Unlock()
			if kept {
				t.Fatal("retired pending review retained private scopes")
			}
		})
	}
}

func TestAbsentAppInspectionStoppedDuringLookupDrainsWithoutPublishing(t *testing.T) {
	a, _, _, selection := absentInspectionApp(t)
	entered := make(chan struct{})
	var once sync.Once
	a.Env.(*sys.Fake).ApplicationLocationsFn = func(ctx context.Context, _ string) ([]string, error) {
		once.Do(func() { close(entered) })
		<-ctx.Done()
		return nil, ctx.Err()
	}
	id := strings.Repeat("c", 32)
	if _, err := a.StartAppInspection(api.AppInspectionRequest{ID: id, Presence: &selection}, nil, nil); err != nil {
		t.Fatal(err)
	}
	select {
	case <-entered:
	case <-time.After(5 * time.Second):
		t.Fatal("lookup did not begin")
	}
	a.mu.Lock()
	entry := a.appInspections[id]
	done := entry.done
	a.mu.Unlock()
	if err := a.StopAppPresence(selection.Session); err != nil {
		t.Fatal(err)
	}
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("retired inspection did not drain")
	}
	a.mu.Lock()
	retained := entry.result != nil || entry.bytes != 0
	state := entry.state.State
	active := a.activeAppInspection
	working := a.workActive
	a.mu.Unlock()
	if retained || state != "cancelled" || active != "" || working {
		t.Fatalf("late retired publication: retained=%v state=%s active=%s work=%v", retained, state, active, working)
	}
}

func TestAbsentAppInspectionStopBetweenItemsKeepsPartialReceiptAndUndo(t *testing.T) {
	a, path, data, selection := absentInspectionApp(t)
	cache := filepath.Join(a.Env.Home(), "Library/Caches/com.example.Notely")
	write(t, filepath.Join(cache, "cached"), 2048)
	id := strings.Repeat("d", 32)
	readyAbsentInspection(t, a, selection, id)
	paths := []string{data, cache}
	plan, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = a.Approve(plan.ID); err != nil {
		t.Fatal(err)
	}
	stopped := false
	result, err := a.Execute(context.Background(), plan.ID, func(event clean.Event) {
		if event.State == "done" && !stopped {
			stopped = true
			if err := a.StopAppPresence(selection.Session); err != nil {
				t.Error(err)
			}
		}
	})
	if err != nil || !stopped || result.Done != 1 || result.Refused != 1 || len(result.Ops) != 2 {
		t.Fatalf("partial stop: %+v %v", result, err)
	}
	for _, op := range result.Ops {
		if op.Result == "done" {
			if err := a.Undo(op.ID); err != nil {
				t.Fatal(err)
			}
		}
	}
	for _, file := range []string{data, filepath.Join(cache, "cached")} {
		if _, err := os.Stat(file); err != nil {
			t.Fatal("partial Undo lost a selected file", err)
		}
	}
}

func TestAbsentAppInspectionRejectsMixedForgedAndBusyObservationIntake(t *testing.T) {
	a, path, _, selection := absentInspectionApp(t)
	requests := []api.AppInspectionRequest{
		{Path: path, Presence: &selection},
		{Paths: []string{path}, Presence: &selection},
		{Presence: &api.AppPresenceSelection{Session: strings.Repeat("9", 32), Candidate: selection.Candidate}},
		{Presence: &api.AppPresenceSelection{Session: selection.Session, Candidate: strings.Repeat("9", 32)}},
		{Presence: &api.AppPresenceSelection{Session: selection.Session, Candidate: "bad"}},
	}
	for _, request := range requests {
		request.ID = strings.Repeat("e", 32)
		if _, err := a.StartAppInspection(request, nil, nil); err == nil {
			t.Fatal("mixed/forged observation intake accepted")
		}
	}
	a.mu.Lock()
	entry := a.appPresence[selection.Session]
	entry.stop = func() {}
	a.mu.Unlock()
	if _, err := a.StartAppInspection(api.AppInspectionRequest{ID: strings.Repeat("e", 32), Presence: &selection}, nil, nil); !errors.Is(err, ErrWorkBusy) {
		t.Fatalf("refreshing owner admitted: %v", err)
	}
	a.mu.Lock()
	entry.stop = nil
	active := a.workActive || a.activeAppInspection != ""
	a.mu.Unlock()
	if active {
		t.Fatal("invalid intake occupied the work lease")
	}
}

func TestAbsentAppInspectionCapsCandidateExpiryAndRenewsOnlyAdmittedOwner(t *testing.T) {
	a, path, data, selection := absentInspectionApp(t)
	env := a.Env.(*sys.Fake)
	a.mu.Lock()
	owner := a.appPresence[selection.Session]
	candidateExpiry := owner.history.Candidates(env.Now())[0].Expires
	a.mu.Unlock()
	env.Time = candidateExpiry.Add(-2 * time.Minute)
	a.mu.Lock()
	owner.expires = env.Now().Add(time.Minute)
	a.mu.Unlock()
	id := strings.Repeat("f", 32)
	state := readyAbsentInspection(t, a, selection, id)
	if !state.Expires.Equal(candidateExpiry) {
		t.Fatalf("candidate lifetime widened: %v, want %v", state.Expires, candidateExpiry)
	}
	a.mu.Lock()
	renewed := owner.expires.Equal(env.Now().Add(appPresenceLifetime))
	a.mu.Unlock()
	if !renewed {
		t.Fatal("explicit admitted review did not renew its observation owner")
	}
	paths := []string{data}
	plan, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths})
	if err != nil || !plan.Expires.Equal(candidateExpiry) {
		t.Fatalf("plan expiry widened: %+v %v", plan, err)
	}
	if _, err := a.Approve(plan.ID); err != nil {
		t.Fatal(err)
	}
	env.Time = candidateExpiry
	if result, err := a.Execute(context.Background(), plan.ID, nil); !errors.Is(err, clean.ErrExpired) || result.Done != 0 {
		t.Fatalf("expired candidate executed: %+v %v", result, err)
	}
}

func TestAbsentAppInspectionConfigChangeDuringReadCannotPublishPrivateScopes(t *testing.T) {
	a, _, data, selection := absentInspectionApp(t)
	entered, release := make(chan struct{}), make(chan struct{})
	var once sync.Once
	releaseRead := presenceRelease(t, release)
	a.Env.(*sys.Fake).ApplicationLocationsFn = func(ctx context.Context, _ string) ([]string, error) {
		once.Do(func() { close(entered) })
		select {
		case <-release:
			return []string{}, nil
		case <-ctx.Done():
			return nil, ctx.Err()
		}
	}
	id := strings.Repeat("8", 32)
	if _, err := a.StartAppInspection(api.AppInspectionRequest{ID: id, Presence: &selection}, nil, nil); err != nil {
		t.Fatal(err)
	}
	select {
	case <-entered:
	case <-time.After(5 * time.Second):
		t.Fatal("lookup did not begin")
	}
	a.mu.Lock()
	entry := a.appInspections[id]
	done := entry.done
	a.mu.Unlock()
	settings := a.Settings()
	settings.Protect = append(settings.Protect, data)
	if _, err := a.SaveSettings(settings); err != nil {
		t.Fatal(err)
	}
	releaseRead()
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("changed configuration did not drain")
	}
	a.mu.Lock()
	retained := entry.result != nil || entry.bytes != 0
	ready := entry.state.State == "ready"
	a.mu.Unlock()
	if retained || ready {
		t.Fatal("changed configuration published old scopes")
	}
}
