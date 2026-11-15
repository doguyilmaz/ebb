//go:build darwin && cgo

package apps

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
)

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
	proof, err := inspection.Proof(selection)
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
