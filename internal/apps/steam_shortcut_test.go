package apps

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestSteamShortcutRequiresASingleLiteralLaunchCommand(t *testing.T) {
	for _, command := range []string{
		`open steam://run/12345`, `exec /usr/bin/open "steam://rungameid/12345"`, `/usr/bin/open 'steam://launch/12345'`,
	} {
		if got := steamLauncherID([]byte("#!/bin/zsh\r\n\r\n# shortcut\r\n" + command + "\r\n")); got != "12345" {
			t.Fatalf("command %q returned %q", command, got)
		}
	}
	for _, command := range []string{
		`# open steam://run/12345`, `open steam://run/0`, `open steam://run/4294967296`,
		`open "steam://run/12345'`, `open 'steam://run/12345' &`, `open steam://run/$app`,
		"echo note\nopen steam://run/12345", "open steam://run/12345\nopen steam://run/2",
		`open steam://run/12345?arg=1`, `open steam://run/12345/`,
	} {
		if got := steamLauncherID([]byte("#!/bin/sh\n" + command)); got != "" {
			t.Fatalf("unexpected launcher %q from %q", got, command)
		}
	}
}

func TestSteamManifestUsesDirectMatchingFieldsAndSafeDirectory(t *testing.T) {
	valid := `"AppState" { "appid" "12345" "installdir" "Game 東京" "InstalledDepots" { "appid" "9876" } }`
	if got := steamManifestDirectory([]byte(valid), "12345"); got != "Game 東京" {
		t.Fatalf("manifest directory = %q", got)
	}
	for _, manifest := range []string{
		`"AppState" { "appid" "54321" "installdir" "Other" }`,
		`"AppState" { "depot" { "appid" "12345" } "installdir" "Other" }`,
		`"AppState" { "appid" "12345" "installdir" "Game" "installdir" "Other" }`,
		`"AppState" { "appid" "12345" "installdir" "../Game" }`,
		`"AppState" { "appid" "12345" "installdir" "..\\Game" }`,
		`"AppState" { "appid" "12345" "installdir" "Game" } "unexpected"`,
		`"AppState" { "appid" "12345" "installdir" "Game"`,
	} {
		if got := steamManifestDirectory([]byte(manifest), "12345"); got != "" {
			t.Fatalf("unexpected directory %q from %q", got, manifest)
		}
	}
}

func TestSteamGameEvidenceDoesNotEnterRemovalSelection(t *testing.T) {
	ctx := context.Background()
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	shortcut := catalogueBundle(t, applications, "Example Game.app", "com.example.steam-shortcut")
	executable := filepath.Join(shortcut, "Contents", "MacOS", "Example")
	steamapps := filepath.Join(home, "Library", "Application Support", "Steam", "steamapps")
	manifest := filepath.Join(steamapps, "appmanifest_12345.acf")
	game := filepath.Join(steamapps, "common", "Example Game")
	put(t, executable, 0)
	put(t, manifest, 0)
	save := filepath.Join(game, "save.bin")
	put(t, save, 512)
	if err := os.WriteFile(executable, []byte("#!/bin/sh\nopen 'steam://run/12345'\n"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.Chmod(executable, 0700); err != nil {
		t.Fatal(err)
	}
	valid := `"AppState" { "appid" "12345" "installdir" "Example Game" }`
	if err := os.WriteFile(manifest, []byte(valid), 0600); err != nil {
		t.Fatal(err)
	}
	inspect := func() *Inspection {
		catalogue := relatedCatalogue(t, applications)
		inspection, err := InspectApplication(ctx, InspectionOptions{Home: home, Threads: 1}, relatedBundle(t, catalogue, shortcut), catalogue, nil)
		if err != nil {
			t.Fatal(err)
		}
		return inspection
	}
	inspection := inspect()
	evidence := inspection.Summary().SteamShortcut
	if evidence == nil || *evidence != (SteamShortcut{AppID: "12345", ManifestPath: manifest, GamePath: game}) {
		t.Fatalf("unexpected evidence: %+v", evidence)
	}
	for _, path := range []string{manifest, game, save} {
		if _, _, err := inspection.Selection([]string{shortcut, path}); err == nil {
			t.Fatalf("Steam evidence entered the removal review: %s", path)
		}
	}
	if _, _, err := inspection.Selection([]string{shortcut}); err != nil {
		t.Fatalf("shortcut itself cannot be reviewed: %v", err)
	}
	evidence.GamePath = "changed by a caller"
	if inspection.Summary().SteamShortcut.GamePath != game {
		t.Fatal("returned evidence aliases the owned snapshot")
	}
	if err := os.WriteFile(manifest, []byte(strings.Replace(valid, "12345", "98765", 1)), 0600); err != nil {
		t.Fatal(err)
	}
	if observed := inspect().Summary().SteamShortcut; observed == nil || *observed != (SteamShortcut{AppID: "12345"}) {
		t.Fatalf("mismatching manifest was attributed to the shortcut: %+v", observed)
	}
	other := filepath.Join(steamapps, "another.acf")
	if err := os.WriteFile(other, []byte(valid), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.Remove(manifest); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(other, manifest); err != nil {
		t.Fatal(err)
	}
	if observed := inspect().Summary().SteamShortcut; observed == nil || *observed != (SteamShortcut{AppID: "12345"}) {
		t.Fatalf("linked manifest was attributed to the shortcut: %+v", observed)
	}
}
