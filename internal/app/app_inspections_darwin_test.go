package app

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func inspectionApp(t *testing.T) (*App, string, string) {
	t.Helper()
	home := t.TempDir()
	env := &sys.Fake{HomeDir: home, GOOS: "darwin", Time: time.Now(), Envs: map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"}, RunFn: func(string, string, ...string) ([]byte, error) { return nil, sys.ErrSandbox }}
	a, err := New(env)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		select {
		case <-a.BeginShutdown():
		case <-time.After(5 * time.Second):
			t.Error("inspection owner did not drain")
		}
	})
	path := filepath.Join(home, "Applications", "Notely.app")
	if err := os.MkdirAll(filepath.Join(path, "Contents"), 0700); err != nil {
		t.Fatal(err)
	}
	doc := `<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.example.Notely</string><key>CFBundleName</key><string>Notely</string><key>CFBundleExecutable</key><string>Notely</string><key>CFBundleShortVersionString</key><string>1.0.0</string></dict></plist>`
	if err := os.WriteFile(filepath.Join(path, "Contents/Info.plist"), []byte(doc), 0600); err != nil {
		t.Fatal(err)
	}
	data := filepath.Join(home, "Library/Preferences/com.example.Notely.plist")
	write(t, data, 512)
	return a, path, data
}

func readyInspection(t *testing.T, a *App, path, id string) api.AppInspectionState {
	t.Helper()
	state, err := a.StartAppInspection(api.AppInspectionRequest{ID: id, Path: path}, nil, nil)
	if err != nil || state.State != "running" {
		t.Fatalf("start: %+v %v", state, err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	state, err = a.AppInspection(ctx, id, true)
	if err != nil || state.State != "ready" || state.Report == nil {
		t.Fatalf("ready: %+v %v", state, err)
	}
	return state
}

func TestAppInspectionBindsTheCatalogueObservationBeforeReadingRelatedFiles(t *testing.T) {
	a, path, data := inspectionApp(t)
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	catalogue, err := a.AppCatalogue(ctx, []string{path})
	if err != nil || len(catalogue.Bundles) != 1 || catalogue.Bundles[0].MetadataRevision == "" {
		t.Fatalf("catalogue: %+v %v", catalogue, err)
	}
	old := catalogue.Bundles[0].MetadataRevision
	info := filepath.Join(path, "Contents", "Info.plist")
	bytes, err := os.ReadFile(info)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(info, []byte(strings.ReplaceAll(string(bytes), "1.0.0", "2.0.0")), 0600); err != nil {
		t.Fatal(err)
	}
	id := strings.Repeat("a", 32)
	seenProgress := make(chan struct{}, 1)
	_, err = a.StartAppInspection(api.AppInspectionRequest{ID: id, Path: path, ExpectedMetadataRevision: old}, func(api.AppInspectionState) {
		select {
		case seenProgress <- struct{}{}:
		default:
		}
	}, nil)
	if err != nil {
		t.Fatal(err)
	}
	failed, err := a.AppInspection(ctx, id, true)
	if err != nil || failed.State != "failed" || failed.ErrorCode != "app-inspection-catalogue-changed" || failed.Report != nil {
		t.Fatalf("stale observation: %+v %v", failed, err)
	}
	select {
	case <-seenProgress:
		t.Fatal("mismatched app started a related-file walk")
	default:
	}
	paths := []string{data}
	if _, err := a.PlanContext(ctx, clean.Request{App: path, AppInspection: id, AppPaths: &paths, Source: "native-app-reset"}); err == nil {
		t.Fatal("stale check produced a cleanup plan")
	}
	current, err := a.AppCatalogue(ctx, []string{path})
	if err != nil || len(current.Bundles) != 1 || current.Bundles[0].MetadataRevision == old {
		t.Fatalf("refresh: %+v %v", current, err)
	}
	id = strings.Repeat("b", 32)
	if _, err := a.StartAppInspection(api.AppInspectionRequest{ID: id, Path: path, ExpectedMetadataRevision: current.Bundles[0].MetadataRevision}, nil, nil); err != nil {
		t.Fatal(err)
	}
	ready, err := a.AppInspection(ctx, id, true)
	if err != nil || ready.State != "ready" || ready.Report == nil || ready.Report.Application.Version != "2.0.0" {
		t.Fatalf("current observation: %+v %v", ready, err)
	}
	if info, err := os.Stat(data); err != nil || info.Size() != 512 {
		t.Fatalf("app data changed: %v %v", info, err)
	}
}

func TestAppInspectionRemovesAndRestoresOwnedAppWithoutAGlobalScan(t *testing.T) {
	a, path, data := inspectionApp(t)
	id := strings.Repeat("a", 32)
	readyInspection(t, a, path, id)
	paths := []string{path, data}
	plan, err := a.PlanContext(context.Background(), clean.Request{App: path, AppInspection: id, AppPaths: &paths, Source: "native-apps"})
	if err != nil || !plan.NeedsApproval || len(plan.Items) != 2 {
		t.Fatalf("plan: %+v %v", plan, err)
	}
	for _, item := range plan.Items {
		if item.Blocked != "" || item.Action.Kind != "trash" {
			t.Fatalf("ineligible plan item: %+v", item)
		}
	}
	if _, err := a.Execute(context.Background(), plan.ID, nil); !errors.Is(err, clean.ErrNeedsApproval) {
		t.Fatalf("approval bypass: %v", err)
	}
	if _, err := a.Approve(plan.ID); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(context.Background(), plan.ID, nil)
	if err != nil || result.Done != 2 || len(result.Ops) != 2 {
		t.Fatalf("execute: %+v %v", result, err)
	}
	for _, target := range paths {
		if _, err := os.Lstat(target); !os.IsNotExist(err) {
			t.Fatalf("target still present: %s %v", target, err)
		}
	}
	if _, err := a.Last(); !errors.Is(err, ErrNeverScanned) {
		t.Fatalf("private removal invented a global scan: %v", err)
	}
	if _, err := a.Execute(context.Background(), plan.ID, nil); !errors.Is(err, ErrPlanFinished) {
		t.Fatalf("single-use review: %v", err)
	}
	for _, op := range result.Ops {
		if op.TrashURL == "" || op.Result != "done" {
			t.Fatalf("missing Trash receipt: %+v", op)
		}
		if err := a.Undo(op.ID); err != nil {
			t.Fatal(err)
		}
	}
	for _, target := range paths {
		if _, err := os.Stat(target); err != nil {
			t.Fatalf("restore: %s %v", target, err)
		}
	}
	if _, err := a.Last(); !errors.Is(err, ErrNeverScanned) {
		t.Fatalf("restore invented a global scan: %v", err)
	}
}

func TestAppInspectionResetUsesExactTargetsAndKeepsTheApplication(t *testing.T) {
	a, path, data := inspectionApp(t)
	id := strings.Repeat("b", 32)
	readyInspection(t, a, path, id)
	for _, bad := range []string{filepath.Dir(data), data + ".new", filepath.Join(a.Env.Home(), "unrelated")} {
		paths := []string{bad}
		if _, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths}); err == nil {
			t.Fatalf("unmeasured target accepted: %s", bad)
		}
	}
	paths := []string{data}
	if _, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths, Paths: []string{data}}); err == nil {
		t.Fatal("mixed ordinary/inspected selection accepted")
	}
	plan, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths, Source: "native-app-reset"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(plan.ID); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(context.Background(), plan.ID, nil)
	if err != nil || result.Done != 1 {
		t.Fatalf("reset: %+v %v", result, err)
	}
	if _, err := os.Stat(path); err != nil {
		t.Fatal("reset removed application", err)
	}
	if _, err := os.Stat(data); !os.IsNotExist(err) {
		t.Fatal("reset data remains", err)
	}
}

func TestAppInspectionKeepsProtectedLocationsOutOfLiveReview(t *testing.T) {
	a, path, preference := inspectionApp(t)
	cache := filepath.Join(a.Env.Home(), "Library/Caches/com.example.Notely")
	write(t, filepath.Join(cache, "data"), 512)
	settings := a.Settings()
	info := filepath.Join(path, "Contents", "Info.plist")
	protected := settings
	protected.Protect = append(append([]string(nil), settings.Protect...), info, preference)
	if _, err := a.SaveSettings(protected); err != nil {
		t.Fatal(err)
	}
	id := strings.Repeat("7", 32)
	state := readyInspection(t, a, path, id)
	kept := map[string]string{path: info, preference: preference}
	for _, item := range state.Report.Locations {
		if rule, ok := kept[item.Path]; ok {
			if item.State != "kept" || !strings.Contains(item.Reason, rule) || item.Bytes != nil || item.ObservationRevision != "" {
				t.Fatalf("protected item: %+v", item)
			}
			delete(kept, item.Path)
		}
	}
	if len(kept) != 0 {
		t.Fatalf("missing protected locations: %v", kept)
	}
	for _, target := range []string{preference, path} {
		paths := []string{target}
		if _, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths}); err == nil {
			t.Fatalf("protected item entered review: %s", target)
		}
	}
	paths := []string{cache}
	plan, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths})
	if err != nil || len(plan.Items) != 1 || plan.Items[0].Blocked != "" {
		t.Fatalf("unprotected cache review: %+v %v", plan, err)
	}
	if _, err := a.SaveSettings(settings); err != nil {
		t.Fatal(err)
	}
	paths = []string{path, preference}
	if _, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths}); !errors.Is(err, ErrAppInspectionChanged) {
		t.Fatalf("outdated inspection: %v", err)
	}
	id = strings.Repeat("8", 32)
	readyInspection(t, a, path, id)
	if _, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths}); err != nil {
		t.Fatal(err)
	}
}

func TestAppInspectionRejectsProtectionChangedDuringMeasurement(t *testing.T) {
	a, path, data := inspectionApp(t)
	id := strings.Repeat("1", 32)
	edited := make(chan error, 1)
	var once sync.Once
	_, err := a.StartAppInspection(api.AppInspectionRequest{ID: id, Path: path}, func(api.AppInspectionState) {
		once.Do(func() {
			settings := a.Settings()
			settings.Protect = append(settings.Protect, data)
			_, err := a.SaveSettings(settings)
			edited <- err
		})
	}, nil)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	state, err := a.AppInspection(ctx, id, true)
	if err != nil || state.State != "failed" || state.Error != ErrAppInspectionChanged.Error() || state.Report != nil {
		t.Fatalf("outdated report: %+v %v", state, err)
	}
	select {
	case err := <-edited:
		if err != nil {
			t.Fatal(err)
		}
	default:
		t.Fatal("protection was never edited")
	}
}

func TestAppInspectionShowsActualNestedWildcardMatches(t *testing.T) {
	a, path, data := inspectionApp(t)
	rule := "~/Library/Caches/**/*.keep"
	settings := a.Settings()
	settings.Protect = append(settings.Protect, rule)
	if _, err := a.SaveSettings(settings); err != nil {
		t.Fatal(err)
	}
	cache := filepath.Join(a.Env.Home(), "Library/Caches/com.example.Notely")
	write(t, filepath.Join(cache, "nested", "review.keep"), 16)
	ready := readyInspection(t, a, path, strings.Repeat("9", 32))
	for _, location := range ready.Report.Locations {
		if location.Path == cache {
			if location.State != "kept" || !strings.Contains(location.Reason, rule) || !strings.Contains(location.Reason, "nested/review.keep") || location.Bytes != nil {
				t.Fatalf("wildcard match: %+v", location)
			}
			paths := []string{data}
			plan, err := a.Plan(clean.Request{App: path, AppInspection: ready.ID, AppPaths: &paths})
			if err != nil || len(plan.Items) != 1 || plan.Items[0].Blocked != "" {
				t.Fatalf("unrelated preference: %+v %v", plan, err)
			}
			return
		}
	}
	t.Fatalf("expected cache in the report: %s", cache)
}

func TestAppInspectionRevalidatesSelectionIdentityAndCurrentProtection(t *testing.T) {
	for _, change := range []string{"content", "protect-before-plan", "protect-after-plan", "metadata"} {
		t.Run(change, func(t *testing.T) {
			a, path, data := inspectionApp(t)
			id := strings.Repeat("c", 32)
			readyInspection(t, a, path, id)
			if change == "protect-before-plan" {
				settings := a.Settings()
				settings.Protect = append(settings.Protect, data)
				if _, err := a.SaveSettings(settings); err != nil {
					t.Fatal(err)
				}
			}
			paths := []string{data}
			plan, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths})
			if change == "protect-before-plan" {
				if !errors.Is(err, ErrAppInspectionChanged) {
					t.Fatalf("configuration change: %v", err)
				}
				return
			}
			if err != nil {
				t.Fatal(err)
			}
			if _, err := a.Approve(plan.ID); err != nil {
				t.Fatal(err)
			}
			switch change {
			case "content":
				write(t, data, 1024)
			case "protect-after-plan":
				settings := a.Settings()
				settings.Protect = append(settings.Protect, data)
				if _, err := a.SaveSettings(settings); err != nil {
					t.Fatal(err)
				}
			case "metadata":
				file := filepath.Join(path, "Contents/Info.plist")
				doc, err := os.ReadFile(file)
				if err != nil {
					t.Fatal(err)
				}
				if err := os.WriteFile(file, []byte(strings.Replace(string(doc), "1.0.0", "1.0.1", 1)), 0600); err != nil {
					t.Fatal(err)
				}
			}
			result, err := a.Execute(context.Background(), plan.ID, nil)
			if !errors.Is(err, ErrAppInspectionChanged) || len(result.Ops) != 0 {
				t.Fatalf("stale review touched data: %+v %v", result, err)
			}
			if _, err := os.Stat(data); err != nil {
				t.Fatal("stale review removed data", err)
			}
		})
	}
}

func TestAppInspectionKeepsExactSystemDaemonReferencesOutsideRemoval(t *testing.T) {
	a, app, _ := inspectionApp(t)
	env := a.Env.(*sys.Fake)
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	env.SystemLaunchDaemonsDir = root
	program := filepath.Join(app, "Contents", "MacOS", "Notely")
	daemon := filepath.Join(root, "different-filename.plist")
	const reason = "This plist configures a system service. It stays outside app removal."
	writeDefinition := func(path, label, target string) {
		t.Helper()
		text := `<plist version="1.0"><dict><key>Label</key><string>` + label + `</string><key>Program</key><string>` + target + `</string></dict></plist>`
		if err := os.WriteFile(path, []byte(text), 0600); err != nil {
			t.Fatal(err)
		}
	}
	writeDefinition(daemon, "org.fixture.system-service", program)
	similar := filepath.Join(root, "com.example.Notely.sibling.plist")
	writeDefinition(similar, "com.example.Notely.sibling", strings.Replace(program, "Notely.app", "NotelyPro.app", 1))
	id := strings.Repeat("9", 32)
	state := readyInspection(t, a, app, id)
	var found bool
	for _, item := range state.Report.Locations {
		switch item.Path {
		case similar:
			t.Error("similar app path or filename was presented as a system reference")
		case daemon:
			found = item.State == "kept" && item.Shared && item.Uncertain && item.Bytes == nil && item.Alloc == nil &&
				item.Reason == reason && item.Relation == "launch-daemon-reference" &&
				item.LaunchAgent != nil && item.LaunchAgent.Scope == "system" && item.LaunchAgent.Target == program
		}
	}
	if !found {
		t.Fatalf("missing exact system service evidence: %+v", state.Report.Locations)
	}
	chosen := []string{daemon}
	if _, err := a.Plan(clean.Request{App: app, AppInspection: id, AppPaths: &chosen}); err == nil {
		t.Fatal("a system daemon entered the removal plan")
	}
	chosen = []string{app}
	plan, err := a.Plan(clean.Request{App: app, AppInspection: id, AppPaths: &chosen})
	if err != nil {
		t.Fatal(err)
	}
	if plan.AppReview == nil {
		t.Fatal("missing app review")
	}
	found = false
	for _, item := range plan.AppReview.Outside {
		if item.Path == daemon {
			found = item.Disposition == "kept" && item.Reason == reason &&
				item.LaunchAgent != nil && item.LaunchAgent.Scope == "system" &&
				item.LaunchAgent.Label == "org.fixture.system-service" && item.LaunchAgent.Target == program
		}
	}
	if !found {
		t.Fatalf("system exclusion disappeared at review: %+v", plan.AppReview.Outside)
	}
}

func TestAppInspectionRechecksSharedLaunchAgentsBeforeUsingAnApprovedReview(t *testing.T) {
	a, app, _ := inspectionApp(t)
	ctx := context.Background()
	env := a.Env.(*sys.Fake)
	shared, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	env.SharedLaunchAgentsDir = shared
	program := filepath.Join(app, "Contents", "MacOS", "Notely")
	write(t, program, 32)
	if err := os.Chmod(program, 0700); err != nil {
		t.Fatal(err)
	}
	label := "com.example.Notely.worker"
	local := filepath.Join(env.Home(), "Library", "LaunchAgents", label+".plist")
	if err := os.MkdirAll(filepath.Dir(local), 0700); err != nil {
		t.Fatal(err)
	}
	definition := func(label, target string) string {
		return `<plist version="1.0"><dict><key>Label</key><string>` + label + `</string><key>Program</key><string>` + target + `</string></dict></plist>`
	}
	writeDefinition := func(path, value string) {
		t.Helper()
		if err := os.WriteFile(path, []byte(value), 0600); err != nil {
			t.Fatal(err)
		}
	}
	localContent := definition(label, program)
	writeDefinition(local, localContent)
	id := strings.Repeat("3", 32)
	readyInspection(t, a, app, id)
	paths := []string{local}
	plan, err := a.Plan(clean.Request{App: app, AppInspection: id, AppPaths: &paths})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(plan.ID); err != nil {
		t.Fatal(err)
	}
	foreign := filepath.Join(shared, "second-name.plist")
	foreignContent := definition(label, "/usr/bin/true")
	writeDefinition(foreign, foreignContent)
	result, err := a.Execute(ctx, plan.ID, nil)
	if !errors.Is(err, ErrAppInspectionChanged) || len(result.Ops) != 0 {
		t.Errorf("approved review crossed a shared label conflict: %+v %v", result, err)
	}
	for file, original := range map[string]string{local: localContent, foreign: foreignContent} {
		if current, err := os.ReadFile(file); err != nil || string(current) != original {
			t.Fatalf("review did not preserve %s: %v", file, err)
		}
	}
	associated := filepath.Join(shared, "another-shared-helper.plist")
	writeDefinition(associated, definition("org.fixture.custom", program))
	id = strings.Repeat("4", 32)
	state := readyInspection(t, a, app, id)
	var conflictShown, sharedShown bool
	for _, item := range state.Report.Locations {
		switch item.Path {
		case local:
			conflictShown = item.State == "kept" && item.LaunchAgent != nil && item.LaunchAgent.ConflictPath == foreign
		case associated:
			sharedShown = item.State == "kept" && item.Shared && item.Bytes == nil && item.LaunchAgent != nil && item.LaunchAgent.Target == program && item.LaunchAgent.Scope == "shared"
		case foreign:
			t.Error("same-label evidence alone was presented as an app-related configuration")
		}
	}
	if !conflictShown || !sharedShown {
		t.Errorf("inspection did not present the shared evidence: conflict=%v reference=%v", conflictShown, sharedShown)
	}
	for _, file := range []string{local, associated, foreign} {
		selection := []string{file}
		if _, err := a.Plan(clean.Request{App: app, AppInspection: id, AppPaths: &selection}); err == nil {
			t.Errorf("shared or ambiguous configuration became selectable: %s", file)
		}
	}
	if err := os.Remove(foreign); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(associated, filepath.Join(shared, "linked.plist")); err != nil {
		t.Fatal(err)
	}
	partial := readyInspection(t, a, app, strings.Repeat("5", 32)).Report
	if partial.Complete {
		t.Error("a linked shared configuration was reported as checked")
	}
	for _, item := range partial.Locations {
		if item.Path == local {
			if item.State != "kept" || item.LaunchAgent == nil || item.LaunchAgent.ConflictPath != "" {
				t.Errorf("partial cross-scope coverage granted eligibility or invented a conflict: %+v", item)
			}
			return
		}
	}
	t.Error("the personal configuration disappeared from the partial report")
}

func TestAppInspectionCancellationDrainsBeforeTheNextHeavyOperation(t *testing.T) {
	a, path, _ := inspectionApp(t)
	id := strings.Repeat("d", 32)
	entered, release := make(chan struct{}), make(chan struct{})
	var once sync.Once
	if _, err := a.StartAppInspection(api.AppInspectionRequest{ID: id, Path: path}, func(api.AppInspectionState) { once.Do(func() { close(entered) }); <-release }, nil); err != nil {
		t.Fatal(err)
	}
	select {
	case <-entered:
	case <-time.After(5 * time.Second):
		close(release)
		t.Fatal("inspection did not reach owned progress")
	}
	if _, err := a.Scan(context.Background(), ScanOptions{Root: a.Env.Home()}, nil); !errors.Is(err, ErrWorkBusy) {
		close(release)
		t.Fatalf("parallel heavy work: %v", err)
	}
	cancelled := make(chan error, 1)
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		state, err := a.CancelAppInspection(ctx, id)
		if err == nil && state.State != "cancelled" {
			err = errors.New("inspection did not cancel")
		}
		cancelled <- err
	}()
	close(release)
	if err := <-cancelled; err != nil {
		t.Fatal(err)
	}
	readyInspection(t, a, path, strings.Repeat("e", 32))
}

func TestAppInspectionKeepsPublishedDiskStateAndExpiresOwnedScopes(t *testing.T) {
	a, path, _ := inspectionApp(t)
	root := filepath.Join(a.Env.Home(), "DiskView")
	write(t, filepath.Join(root, "data"), 4096)
	last, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil)
	if err != nil {
		t.Fatal(err)
	}
	before, err := os.ReadFile(a.statePath("last.json"))
	if err != nil {
		t.Fatal(err)
	}
	id := strings.Repeat("f", 32)
	readyInspection(t, a, path, id)
	after, err := os.ReadFile(a.statePath("last.json"))
	if err != nil || string(after) != string(before) {
		t.Fatal("private inspection replaced saved scan", err)
	}
	if current, err := a.Last(); err != nil || current != last {
		t.Fatal("private inspection replaced live snapshot", err)
	}
	a.mu.Lock()
	entry := a.appInspections[id]
	entry.expiry.Reset(time.Millisecond)
	a.mu.Unlock()
	deadline := time.NewTimer(5 * time.Second)
	defer deadline.Stop()
	ticker := time.NewTicker(time.Millisecond)
	defer ticker.Stop()
	for {
		a.mu.Lock()
		expired := entry.result == nil && entry.bytes == 0 && entry.state.State == "expired"
		a.mu.Unlock()
		if expired {
			break
		}
		select {
		case <-ticker.C:
		case <-deadline.C:
			t.Fatal("expired inspection retained its arena")
		}
	}
}

func TestAppInspectionPreservesCompletedReceiptWhenDiskViewFollowupFails(t *testing.T) {
	a, path, data := inspectionApp(t)
	if _, err := a.Scan(context.Background(), ScanOptions{Root: a.Env.Home()}, nil); err != nil {
		t.Fatal(err)
	}
	id := strings.Repeat("2", 32)
	readyInspection(t, a, path, id)
	paths := []string{data}
	plan, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths, Source: "native-app-reset"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(plan.ID); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(a.statePath("last.json"), []byte("invalid snapshot fixture"), 0600); err != nil {
		t.Fatal(err)
	}
	result, err := a.Execute(context.Background(), plan.ID, nil)
	if err == nil || result.Done != 1 || len(result.Ops) != 1 || result.Ops[0].Result != "done" || result.Ops[0].TrashURL == "" {
		t.Fatalf("followup lost actual action: %+v %v", result, err)
	}
	if _, err := os.Stat(data); !os.IsNotExist(err) {
		t.Fatal("reported completed reset did not move its data", err)
	}
	if _, err := os.Stat(path); err != nil {
		t.Fatal("data reset removed app", err)
	}
}

func TestAppInspectionReleasedReviewCannotFallBackToOrdinaryScanExecution(t *testing.T) {
	a, path, data := inspectionApp(t)
	if _, err := a.Scan(context.Background(), ScanOptions{Root: a.Env.Home()}, nil); err != nil {
		t.Fatal(err)
	}
	id := strings.Repeat("3", 32)
	readyInspection(t, a, path, id)
	paths := []string{data}
	plan, err := a.Plan(clean.Request{App: path, AppInspection: id, AppPaths: &paths})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(plan.ID); err != nil {
		t.Fatal(err)
	}
	a.mu.Lock()
	entry := a.plans[plan.ID]
	entry.privateProofExpiry.Reset(time.Millisecond)
	a.mu.Unlock()
	deadline := time.NewTimer(5 * time.Second)
	defer deadline.Stop()
	ticker := time.NewTicker(time.Millisecond)
	defer ticker.Stop()
	for {
		a.mu.Lock()
		released := entry.appInspection == nil
		a.mu.Unlock()
		if released {
			break
		}
		select {
		case <-ticker.C:
		case <-deadline.C:
			t.Fatal("expired review retained proof")
		}
	}
	if result, err := a.Execute(context.Background(), plan.ID, nil); !errors.Is(err, clean.ErrExpired) || len(result.Ops) != 0 {
		t.Fatalf("released private proof used ordinary scan: %+v %v", result, err)
	}
	if _, err := os.Stat(data); err != nil {
		t.Fatal("expired review removed data", err)
	}
}

func TestAppInspectionCacheRetainsAtMostThreeMeasuredContexts(t *testing.T) {
	a, path, _ := inspectionApp(t)
	for _, digit := range []string{"4", "5", "6", "7"} {
		readyInspection(t, a, path, strings.Repeat(digit, 32))
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	var count int
	var bytes uint64
	for _, entry := range a.appInspections {
		if entry.result != nil {
			count++
			bytes += entry.bytes
		}
	}
	if count != 3 || bytes > maxAppInspectionBytes {
		t.Fatalf("retained contexts: %d %d", count, bytes)
	}
}

func TestAppInspectionCancellationCanOvertakeStartWithoutOrphaningWork(t *testing.T) {
	a, path, _ := inspectionApp(t)
	id := strings.Repeat("8", 32)
	state, err := a.CancelAppInspection(context.Background(), id)
	if err != nil || state.State != "cancelled" {
		t.Fatalf("preemptive cancel: %+v %v", state, err)
	}
	if _, err := a.StartAppInspection(api.AppInspectionRequest{ID: id, Path: path}, nil, nil); err == nil {
		t.Fatal("retired request started after cancellation")
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := a.StartAppInspectionContext(ctx, api.AppInspectionRequest{ID: strings.Repeat("9", 32), Path: path}, nil, nil); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancelled caller admitted work: %v", err)
	}
	a.mu.Lock()
	active := a.workActive || a.activeAppInspection != ""
	a.mu.Unlock()
	if active {
		t.Fatal("cancelled start retained a heavy-operation lease")
	}
	readyInspection(t, a, path, strings.Repeat("0", 32))
}
