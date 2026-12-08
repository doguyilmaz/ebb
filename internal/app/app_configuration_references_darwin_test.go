package app

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/clean"
)

func TestConfigurationReferencesFromCompletedAppTrashPreserveSettingsAndUndo(t *testing.T) {
	a, application, preferences := inspectionApp(t)
	ctx := context.Background()
	home, err := filepath.EvalSymlinks(a.Env.Home())
	if err != nil {
		t.Fatal(err)
	}
	settings := filepath.Join(home, ".zshrc")
	script := []byte("Fixture-private-content=keep\nexport TOOL=\"" + application +
		"/Contents/MacOS/Notely\"\nsource \"$HOME/Applications/Notely.app/tool\"\n" +
		"source \"" + application + ".backup\"\n")
	if err := os.WriteFile(settings, script, 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(settings, filepath.Join(home, ".zprofile")); err != nil {
		t.Fatal(err)
	}
	id := strings.Repeat("a", 32)
	readyInspection(t, a, application, id)
	targets := []string{application}
	plan, err := a.Plan(clean.Request{App: application, AppInspection: id, AppPaths: &targets, Source: "native-app-reset"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(plan.ID); err != nil {
		t.Fatal(err)
	}
	removed, err := a.Execute(ctx, plan.ID, nil)
	if err != nil || removed.Done != 1 || len(removed.Ops) != 1 {
		t.Fatalf("owned app trash: %+v %v", removed, err)
	}
	op := removed.Ops[0]
	logPath := a.statePath("oplog.jsonl")
	before, err := os.ReadFile(logPath)
	if err != nil {
		t.Fatal(err)
	}
	got, err := a.AppConfigurationReferences(ctx, op.ID)
	want := []apps.ConfigurationReference{{Path: settings, Line: 2}, {Path: settings, Line: 3}}
	if err != nil || got.OriginalPath != op.Path || got.OperationID != op.ID || got.FilesChecked != 1 ||
		got.FilesSkipped != 1 || got.Limited || !slices.Equal(got.Locations, want) {
		t.Fatalf("settings references: %+v %v", got, err)
	}
	encoded, err := json.Marshal(got)
	if err != nil || bytes.Contains(encoded, []byte("Fixture-private-content")) || bytes.Contains(encoded, []byte("export TOOL")) {
		t.Fatal("settings content must not enter the response")
	}
	if current, err := os.ReadFile(settings); err != nil || !bytes.Equal(script, current) {
		t.Fatal("settings bytes changed", err)
	}
	if current, err := os.ReadFile(logPath); err != nil || !bytes.Equal(before, current) {
		t.Fatal("the read-only check changed history", err)
	}
	if _, err := os.Stat(preferences); err != nil {
		t.Fatal("the independent data file must remain", err)
	}
	if err := a.Undo(op.ID); err != nil {
		t.Fatal(err)
	}
	if _, err := a.AppConfigurationReferences(ctx, op.ID); !errors.Is(err, ErrAppConfigurationReturned) {
		t.Fatalf("restored app stayed eligible: %v", err)
	}
}
