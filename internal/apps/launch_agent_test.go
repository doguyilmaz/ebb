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
