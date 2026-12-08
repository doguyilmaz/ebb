package apps

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestRelatedLaunchAgentRequiresTheSelectedAppsProgram(t *testing.T) {
	ctx := context.Background()
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	appID := "org.fixture.Studio"
	selected := catalogueBundle(t, applications, "Studio.app", appID)
	other := catalogueBundle(t, applications, "Other.app", "org.fixture.Other")
	program := filepath.Join(selected, "Contents", "MacOS", "Example")
	otherProgram := filepath.Join(other, "Contents", "MacOS", "Example")
	for _, executable := range []string{program, otherProgram} {
		put(t, executable, 24)
		if err := os.Chmod(executable, 0700); err != nil {
			t.Fatal(err)
		}
	}
	root := filepath.Join(home, "Library", "LaunchAgents")
	if err := os.MkdirAll(root, 0700); err != nil {
		t.Fatal(err)
	}
	definition := func(label, fields string) []byte {
		return []byte(`<?xml version="1.0"?><plist version="1.0"><dict><key>Label</key><string>` + label + `</string>` + fields + `</dict></plist>`)
	}
	programField := func(path string) string { return `<key>Program</key><string>` + path + `</string>` }
	arrayField := func(path string) string {
		return `<key>ProgramArguments</key><array><string>` + path + `</string><string>--fixture</string></array>`
	}
	fixtures := []struct {
		name, label, fields string
		kept                bool
	}{
		{"valid", appID + ".helper", programField(program), false},
		{"argv", appID + ".argv", arrayField(program), false},
		{"different-app", appID + ".other", programField(otherProgram), true},
		{"different-label", "org.fixture.Other.agent", programField(program), true},
		{"conflicting-fields", appID + ".conflict", programField(otherProgram) + arrayField(program), true},
		{"duplicate", appID + ".duplicate", programField(otherProgram) + programField(program), true},
		{"missing", appID + ".missing", programField(program + ".missing"), true},
		{"relative", appID + ".relative", `<key>BundleProgram</key><string>Contents/MacOS/Example</string>`, true},
		{"alternate-root", appID + ".alternate-root", programField(program) + `<key>RootDirectory</key><string>/owned-chroot</string>`, true},
	}
	for _, fixture := range fixtures {
		path := filepath.Join(root, appID+"."+fixture.name+".plist")
		if err := os.WriteFile(path, definition(fixture.label, fixture.fields), 0600); err != nil {
			t.Fatal(err)
		}
	}
	cat := relatedCatalogue(t, applications)
	check, err := DiscoverRelated(ctx, home, relatedBundle(t, cat, selected), cat)
	if err != nil {
		t.Fatal(err)
	}
	for _, fixture := range fixtures {
		path := filepath.Join(root, appID+"."+fixture.name+".plist")
		var found bool
		for _, loc := range check.Locations {
			if loc.Path != path {
				continue
			}
			found = true
			if loc.Uncertain != fixture.kept || (loc.KeptBecause != "") != fixture.kept {
				t.Errorf("%s: %+v", fixture.name, loc)
			}
			if loc.LaunchAgent == nil || loc.LaunchAgent.Label != fixture.label || (loc.LaunchAgent.Match == "verified") == fixture.kept {
				t.Errorf("%s: inaccurate configuration evidence: %+v", fixture.name, loc.LaunchAgent)
			}
		}
		if !found {
			t.Errorf("%s: matching configuration should remain visible", fixture.name)
		}
	}
	if err := check.Revalidate(ctx); err != nil {
		t.Fatal(err)
	}
	valid := filepath.Join(root, appID+".valid.plist")
	if err := os.WriteFile(valid, definition(appID+".helper", programField(otherProgram)), 0600); err != nil {
		t.Fatal(err)
	}
	if err := check.Revalidate(ctx); err == nil {
		t.Fatal("changed LaunchAgent retained a review proof")
	}
	again, err := DiscoverRelated(ctx, home, relatedBundle(t, cat, selected), cat)
	if err != nil {
		t.Fatal(err)
	}
	for _, loc := range again.Locations {
		if loc.Path == valid {
			if !loc.Uncertain || !strings.Contains(loc.KeptBecause, "points outside") {
				t.Fatalf("changed configuration lacked an ownership explanation: %+v", loc)
			}
			return
		}
	}
	t.Fatal("the changed configuration should still appear in the inspection")
}

func TestRelatedLaunchAgentKeepsSameLabelConfigurationsAndRetiresOlderProof(t *testing.T) {
	ctx := context.Background()
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	selected := catalogueBundle(t, applications, "Studio.app", "org.fixture.Studio")
	program := filepath.Join(selected, "Contents", "MacOS", "Example")
	put(t, program, 24)
	if err := os.Chmod(program, 0700); err != nil {
		t.Fatal(err)
	}
	label := "org.fixture.Studio.worker"
	named := filepath.Join(home, "Library", "LaunchAgents", label+".plist")
	if err := os.MkdirAll(filepath.Dir(named), 0700); err != nil {
		t.Fatal(err)
	}
	write := func(path, label, target string) {
		t.Helper()
		data := []byte(`<plist version="1.0"><dict><key>Label</key><string>` + label + `</string><key>Program</key><string>` + target + `</string></dict></plist>`)
		if err := os.WriteFile(path, data, 0600); err != nil {
			t.Fatal(err)
		}
	}
	write(named, label, program)
	write(filepath.Join(filepath.Dir(named), "case-distinct.plist"), strings.ToUpper(label), "/usr/bin/true")
	cat := relatedCatalogue(t, applications)
	bundle := relatedBundle(t, cat, selected)
	inspect := func() RelatedCandidates {
		t.Helper()
		result, err := DiscoverRelated(ctx, home, bundle, cat)
		if err != nil {
			t.Fatal(err)
		}
		return result
	}
	before := inspect()
	if len(before.Locations) != 1 || before.Locations[0].Uncertain || len(before.launchAgents) != 1 {
		t.Fatalf("the original definition was not independently reviewable: %+v", before.Locations)
	}
	conflict := filepath.Join(filepath.Dir(named), "other-filename.plist")
	write(conflict, label, "/usr/bin/true")
	after := inspect()
	if len(after.Locations) != 1 || !after.Locations[0].Uncertain || len(after.launchAgents) != 0 || !strings.Contains(after.Locations[0].KeptBecause, "same service label") {
		t.Errorf("the second file did not keep the ambiguous configuration: %+v", after.Locations)
	} else if after.Locations[0].LaunchAgent == nil || after.Locations[0].LaunchAgent.ConflictPath != conflict || after.Locations[0].LaunchAgent.Match == "verified" {
		t.Errorf("conflict evidence does not point to the other definition: %+v", after.Locations[0].LaunchAgent)
	}
	if err := before.Revalidate(ctx); err == nil {
		t.Error("a previously reviewable configuration retained its proof after the second file appeared")
	}
	if err := os.Remove(conflict); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(named, filepath.Join(filepath.Dir(named), "unobserved-link.plist")); err != nil {
		t.Fatal(err)
	}
	partial := inspect()
	if partial.Complete || len(partial.Locations) != 1 || !partial.Locations[0].Uncertain || len(partial.launchAgents) != 0 ||
		!strings.Contains(partial.Locations[0].KeptBecause, "could not be checked") || partial.Locations[0].LaunchAgent.ConflictPath != "" {
		t.Errorf("incomplete coverage was treated as verified or invented a matching label: %+v", partial.Locations)
	}
}
