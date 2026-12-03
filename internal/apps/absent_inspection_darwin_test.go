//go:build darwin && cgo

package apps

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
)

func TestAbsentInspectionShowsConfiguredLaunchAgentTargetsWithoutSelectingThem(t *testing.T) {
	env, observation, app, _ := absentFixture(t)
	root := filepath.Join(env.Home(), "Library", "LaunchAgents")
	if err := os.MkdirAll(root, 0700); err != nil {
		t.Fatal(err)
	}
	target := filepath.Join(app, "Contents", "MacOS", "Helper")
	fixtures := []struct{ file, label, key, program, kind, match string }{
		{"org.example.Studio.plist", "org.example.Studio.old", "Program", target, "program", "earlier-path"},
		{"old-service.plist", "org.example.old", "ProgramArguments", target, "program", "earlier-path"},
		{"org.example.Studio.managed.plist", "org.example.Studio.managed", "BundleProgram", "Contents/MacOS/Managed", "bundle-relative", "recorded"},
		{"org.example.Studio.binary.plist", "org.example.Studio.binary", "Program", target, "program", "earlier-path"},
		{"old-binary-job.binary.plist", "org.example.old.binary", "Program", target, "program", "earlier-path"},
		{"old-binary-arguments.binary.plist", "org.example.old.arguments", "ProgramArguments", target, "program", "earlier-path"},
		{"other.plist", "org.example.other", "Program", strings.Replace(target, "Studio.app", "StudioPro.app", 1), "", ""},
		{"rooted.plist", "org.example.rooted", "Program", target, "", ""},
		{"other.binary.plist", "org.example.other.binary", "ProgramArguments", strings.Replace(target, "Studio.app", "StudioPro.app", 1), "", ""},
		{"rooted.binary.plist", "org.example.rooted.binary", "Program", target, "", ""},
		{"outside.binary.plist", "org.example.outside.binary", "ProgramArguments", target, "", ""},
		{"managed.binary.plist", "org.example.managed.binary", "BundleProgram", "Contents/MacOS/Managed", "", ""},
	}
	for _, sample := range fixtures {
		fields := fmt.Sprintf("<key>%s</key><string>%s</string>", sample.key, sample.program)
		if sample.key == "ProgramArguments" {
			fields = fmt.Sprintf("<key>%s</key><array><string>%s</string><string>--fixture-argument-not-reported</string></array>", sample.key, sample.program)
		}
		if strings.HasPrefix(sample.file, "rooted.") {
			fields += "<key>RootDirectory</key><string>/another-root</string>"
		}
		if sample.file == "outside.binary.plist" {
			fields += "<key>Program</key><string>/usr/bin/true</string>"
		}
		data := fmt.Sprintf(`<plist version="1.0"><dict><key>Label</key><string>%s</string>%s</dict></plist>`, sample.label, fields)
		path := filepath.Join(root, sample.file)
		if err := os.WriteFile(path, []byte(data), 0600); err != nil {
			t.Fatal(err)
		}
		if strings.HasSuffix(sample.file, ".binary.plist") {
			if output, err := exec.Command("/usr/bin/plutil", "-convert", "binary1", path).CombinedOutput(); err != nil {
				t.Fatalf("write binary fixture: %s (%v)", output, err)
			}
		}
	}
	ctx := context.Background()
	absent, catalogue, err := observation.VerifyAbsent(ctx, env)
	if err != nil {
		t.Fatal(err)
	}
	inspection, err := InspectAbsentApplication(ctx, InspectionOptions{Home: env.Home(), Threads: 2}, absent, catalogue, nil)
	if err != nil {
		t.Fatal(err)
	}
	results := make(map[string]InspectedLocation)
	for _, location := range inspection.Summary().Locations {
		results[filepath.Base(location.Path)] = location
	}
	for _, sample := range fixtures[:6] {
		location, ok := results[sample.file]
		if !ok || location.State != "kept" || !location.Uncertain || location.Bytes != nil {
			t.Errorf("%s must be listed and kept without size: %+v", sample.file, location)
			continue
		}
		if _, _, err := inspection.Selection([]string{location.Path}); err == nil {
			t.Errorf("historical configuration became selectable: %s", location.Path)
		}
		if want := (LaunchAgentReference{Label: sample.label, Target: sample.program, TargetKind: sample.kind, Match: sample.match}); location.LaunchAgent == nil || *location.LaunchAgent != want {
			t.Errorf("configured target evidence in %s: got %+v, want %+v", sample.file, location.LaunchAgent, want)
		}
	}
	for _, sample := range fixtures[6:] {
		if _, ok := results[sample.file]; ok {
			t.Errorf("unrelated configuration listed: %s", sample.file)
		}
	}
	exported := results["old-service.plist"].LaunchAgent
	if exported == nil {
		t.Fatal("missing earlier-path evidence")
	}
	exported.Target = "/changed-copy"
	for _, location := range inspection.Summary().Locations {
		if filepath.Base(location.Path) == "old-service.plist" && (location.LaunchAgent == nil || location.LaunchAgent.Target != target) {
			t.Fatal("mutating the exported reference changed inspection evidence")
		}
	}
}

func TestAbsentLaunchAgentReferenceBudgetKeepsExistingNamedEvidence(t *testing.T) {
	env, observation, app, _ := absentFixture(t)
	root := filepath.Join(env.Home(), "Library", "LaunchAgents")
	if err := os.MkdirAll(root, 0700); err != nil {
		t.Fatal(err)
	}
	for index := range 257 {
		data := []byte(`<plist version="1.0"><dict><key>Label</key><string>org.example.unrelated</string><key>Program</key><string>/usr/bin/true</string></dict></plist>`)
		if err := os.WriteFile(filepath.Join(root, fmt.Sprintf("other-%03d.plist", index)), data, 0600); err != nil {
			t.Fatal(err)
		}
	}
	named := filepath.Join(root, "org.example.Studio.plist")
	target := filepath.Join(app, "Contents", "MacOS", "Helper")
	data := fmt.Sprintf(`<plist version="1.0"><dict><key>Label</key><string>org.example.Studio.worker</string><key>Program</key><string>%s</string></dict></plist>`, target)
	if err := os.WriteFile(named, []byte(data), 0600); err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	absent, catalogue, err := observation.VerifyAbsent(ctx, env)
	if err != nil {
		t.Fatal(err)
	}
	result, err := DiscoverAbsentRelated(ctx, env.Home(), absent, catalogue)
	if err != nil {
		t.Fatal(err)
	}
	if result.Complete || len(result.Issues) != 1 || !strings.Contains(result.Issues[0].Message, "LaunchAgent program references") {
		t.Fatalf("bounded coverage was not reported: complete=%v issues=%+v", result.Complete, result.Issues)
	}
	if len(result.Locations) != 1 || result.Locations[0].Path != named || result.Locations[0].LaunchAgent == nil || result.Locations[0].LaunchAgent.Target != target {
		t.Fatalf("unrelated definitions hid or displaced exact named evidence: %+v", result.Locations)
	}
}

func TestAbsentInspectionKeepsAConfigurationFromTheSharedDirectory(t *testing.T) {
	env, observed, app, _ := absentFixture(t)
	shared, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(shared, "differently-named.plist")
	binary := filepath.Join(shared, "older-worker.plist")
	program := filepath.Join(app, "Contents", "MacOS", "Worker")
	data := fmt.Sprintf(`<plist version="1.0"><dict><key>Label</key><string>org.example.worker</string><key>Program</key><string>%s</string></dict></plist>`, program)
	if err := os.WriteFile(path, []byte(data), 0600); err != nil {
		t.Fatal(err)
	}
	data = fmt.Sprintf(`<plist version="1.0"><dict><key>Label</key><string>org.example.older.worker</string><key>ProgramArguments</key><array><string>%s</string></array></dict></plist>`, program)
	if err := os.WriteFile(binary, []byte(data), 0600); err != nil {
		t.Fatal(err)
	}
	if output, err := exec.Command("/usr/bin/plutil", "-convert", "binary1", binary).CombinedOutput(); err != nil {
		t.Fatalf("write shared binary fixture: %s (%v)", output, err)
	}
	ctx := context.Background()
	absent, catalogue, err := observed.VerifyAbsent(ctx, env)
	if err != nil {
		t.Fatal(err)
	}
	inspection, err := InspectAbsentApplication(ctx, InspectionOptions{Home: env.Home(), SharedLaunchAgents: shared}, absent, catalogue, nil)
	if err != nil {
		t.Fatal(err)
	}
	report := inspection.Summary()
	if len(report.Locations) != 2 || !report.Complete {
		t.Fatalf("shared evidence failed without a per-user plist: %+v", report)
	}
	for index, item := range report.Locations {
		if item.Path != []string{path, binary}[index] || item.State != "kept" || !item.Shared || item.Bytes != nil || item.LaunchAgent == nil ||
			item.LaunchAgent.Scope != "shared" || item.LaunchAgent.Match != "earlier-path" || item.LaunchAgent.Target != program {
			t.Fatalf("unsafe or incomplete historical shared evidence: %+v", item)
		}
		if _, _, err := inspection.Selection([]string{item.Path}); err == nil {
			t.Fatal("shared configuration became eligible as historical app data")
		}
	}
}

func TestAbsentInspectionKeepsABinarySystemDaemonWithAnEarlierProgramPath(t *testing.T) {
	env, observed, app, _ := absentFixture(t)
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(root, "vendor-service.plist")
	program := filepath.Join(app, "Contents", "MacOS", "Worker")
	data := fmt.Sprintf(`<plist version="1.0"><dict><key>Label</key><string>org.fixture.worker</string><key>ProgramArguments</key><array><string>%s</string><string>--fixture-value-not-reported</string></array></dict></plist>`, program)
	if err := os.WriteFile(path, []byte(data), 0600); err != nil {
		t.Fatal(err)
	}
	if output, err := exec.Command("/usr/bin/plutil", "-convert", "binary1", path).CombinedOutput(); err != nil {
		t.Fatalf("write binary fixture: %s (%v)", output, err)
	}
	ctx := context.Background()
	absent, catalogue, err := observed.VerifyAbsent(ctx, env)
	if err != nil {
		t.Fatal(err)
	}
	inspection, err := InspectAbsentApplication(ctx, InspectionOptions{Home: env.Home(), SystemLaunchDaemons: root}, absent, catalogue, nil)
	if err != nil {
		t.Fatal(err)
	}
	report := inspection.Summary()
	if len(report.Locations) != 1 || !report.Complete {
		t.Fatalf("missing historical configuration: %+v", report)
	}
	item := report.Locations[0]
	if item.Path != path || !item.Shared || item.State != "kept" || item.Bytes != nil ||
		item.LaunchAgent == nil || item.LaunchAgent.Scope != "system" ||
		item.LaunchAgent.Match != "earlier-path" || item.LaunchAgent.Target != program {
		t.Fatalf("wrong historical system evidence: %+v", item)
	}
	if _, _, err := inspection.Selection([]string{path}); err == nil {
		t.Fatal("historical system configuration acquired removal authority")
	}
}

func TestAbsentInspectionKeepsRegistrationsReferringToTheEarlierBundle(t *testing.T) {
	env, observed, app, _ := absentFixture(t)
	library, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	program := filepath.Join(app, "Contents/MacOS/Worker")
	user := filepath.Join(env.Home(), "Library/Application Support/Microsoft Edge Beta/NativeMessagingHosts/example.json")
	system := filepath.Join(library, "Application Support/Mozilla/NativeMessagingHosts/example.json")
	writeNativeHostFixture(t, user, program)
	brave := filepath.Join(env.Home(), "Library/Application Support/BraveSoftware/Brave-Browser/NativeMessagingHosts/example.json")
	writeNativeHostFixture(t, brave, program)
	writeNativeHostFixture(t, system, program)
	writeNativeHostFixture(t, filepath.Join(filepath.Dir(system), "neighbor.json"), app+"-Other/Worker")
	ctx := context.Background()
	absent, catalogue, err := observed.VerifyAbsent(ctx, env)
	if err != nil {
		t.Fatal(err)
	}
	inspection, err := InspectAbsentApplication(ctx, InspectionOptions{Home: env.Home(), SystemBrowserLibrary: library}, absent, catalogue, nil)
	if err != nil {
		t.Fatal(err)
	}
	items := inspection.Summary().Locations
	if len(items) != 3 {
		t.Fatalf("expected three historical registrations only: %+v", items)
	}
	for _, item := range items {
		host := item.NativeHost
		if host == nil || !host.Historical || host.Program != program || item.State != "kept" || !item.Uncertain ||
			item.Bytes != nil || item.Reason == "" || item.Shared != (item.Path == system) || (host.Scope == "system") != item.Shared {
			t.Fatalf("incorrect historical evidence: %+v", item)
		}
		if _, _, err := inspection.Selection([]string{item.Path}); err == nil {
			t.Fatal("historical registration became eligible for removal")
		}
	}
}

func TestAbsentInspectionMeasuresFreshExactDataAndKeepsHistoricalAndSharedMatches(t *testing.T) {
	env, observation, app, _ := absentFixture(t)
	files := map[string]int{
		"Library/Preferences/org.example.Studio.plist":           512,
		"Library/Caches/org.example.Studio/data":                 2048,
		"Library/Application Support/Studio/keep":                128,
		"Library/Group Containers/group.org.example.Studio/keep": 128,
		"Library/Application Scripts/org.example.Studio/keep":    128,
		"Library/LaunchAgents/org.example.Studio.plist":          128,
	}
	for relative, n := range files {
		path := filepath.Join(env.Home(), relative)
		if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, make([]byte, n), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	absent, catalogue, err := observation.VerifyAbsent(context.Background(), env)
	if err != nil {
		t.Fatal(err)
	}
	inspection, err := InspectAbsentApplication(context.Background(), InspectionOptions{Home: env.Home(), Threads: 2}, absent, catalogue, nil)
	if err != nil {
		t.Fatal(err)
	}
	report := inspection.Summary()
	if !report.ApplicationMissing || !report.Complete || report.Application.Path != app || report.Signature.MetadataChecked {
		t.Fatalf("absence report: %+v", report)
	}
	measured, kept := 0, 0
	for _, location := range report.Locations {
		if location.Path == app || location.Role != "data" {
			t.Fatal("missing bundle became a removal item")
		}
		if location.State == "measured" {
			measured++
			if location.Bytes == nil || *location.Bytes == 0 {
				t.Fatal("fresh data not measured")
			}
		} else {
			kept++
			if location.Bytes != nil || location.Reason == "" {
				t.Fatal("historical/shared data offered an invented measurement")
			}
		}
	}
	if measured != 2 || kept != 4 {
		t.Fatalf("locations measured/kept: %d %d", measured, kept)
	}
	selection := []string{filepath.Join(env.Home(), "Library/Preferences/org.example.Studio.plist"), filepath.Join(env.Home(), "Library/Caches/org.example.Studio")}
	selected, scopes, err := inspection.Selection(selection)
	if err != nil || len(scopes) != 2 || len(selected.Leftovers) != 2 || selected.Bytes != 0 {
		t.Fatalf("exact data selection: %+v %v", selected, err)
	}
	copy := selected.AbsentApplication()
	*copy = AbsentApplication{}
	if err := selected.AbsentApplication().CheckLocation(context.Background()); err != nil {
		t.Fatal("public accessor rewrote private inspection evidence", err)
	}
	for _, path := range []string{app, filepath.Dir(selection[0]), filepath.Join(env.Home(), "Library/Application Support/Studio"), filepath.Join(env.Home(), "Library/LaunchAgents/org.example.Studio.plist")} {
		if _, _, err := inspection.Selection([]string{path}); err == nil {
			t.Fatal("unmeasured/uncertain selection allowed", path)
		}
	}
	_, _, proof, err := inspection.ReviewSelection(selection)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := proof.Refresh(context.Background()); err != nil {
		t.Fatal("fresh proof could not refresh", err)
	}
	if err := os.WriteFile(selection[0], []byte("changed after review"), 0o600); err != nil {
		t.Fatal(err)
	}
	if _, err := proof.Refresh(context.Background()); err == nil {
		t.Fatal("changed reviewed file survived refresh")
	}
}

func BenchmarkAbsentDataInspection(b *testing.B) {
	env, observation, _, _ := absentFixture(b)
	preference := filepath.Join(env.Home(), "Library/Preferences/org.example.Studio.plist")
	if err := os.MkdirAll(filepath.Dir(preference), 0o700); err != nil {
		b.Fatal(err)
	}
	if err := os.WriteFile(preference, make([]byte, 512), 0o600); err != nil {
		b.Fatal(err)
	}
	cache := filepath.Join(env.Home(), "Library/Caches/org.example.Studio")
	if err := os.MkdirAll(cache, 0o700); err != nil {
		b.Fatal(err)
	}
	for i := range 128 {
		if err := os.WriteFile(filepath.Join(cache, fmt.Sprintf("cached-%03d", i)), make([]byte, 1024), 0o600); err != nil {
			b.Fatal(err)
		}
	}
	b.ReportAllocs()
	b.ResetTimer()
	for range b.N {
		absent, catalogue, err := observation.VerifyAbsent(context.Background(), env)
		if err != nil {
			b.Fatal(err)
		}
		inspection, err := InspectAbsentApplication(context.Background(), InspectionOptions{Home: env.Home(), Threads: 2}, absent, catalogue, nil)
		if err != nil {
			b.Fatal(err)
		}
		if _, _, err := inspection.Selection([]string{preference, cache}); err != nil {
			b.Fatal(err)
		}
	}
}
