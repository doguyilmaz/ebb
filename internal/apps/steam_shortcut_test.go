package apps

import (
	"context"
	"os"
	"path/filepath"
	"reflect"
	"strconv"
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

func TestSteamIndexScopesModernLibrariesToTheExactApp(t *testing.T) {
	valid := `"libraryfolders" {
		"metadata" { "path" "/ignored" "apps" { "12345" "0" } }
		"0" { "path" "/home/No match" "apps" { "123456" "2" } }
		"1" { "path" "/home/Owned Games 東京" "apps" { "12345" "9" } }
		"2" "/home/Legacy Games"
	}`
	want := []steamIndexLibrary{{path: "/home/Owned Games 東京", listed: true}, {path: "/home/Legacy Games"}}
	if got, ok := steamIndexedLibraries([]byte(valid), "12345"); !ok || !reflect.DeepEqual(got, want) {
		t.Fatalf("library index = %+v, valid=%v", got, ok)
	}
	for _, invalid := range []string{
		`"libraryfolders" { "0" { "path" "/first" "path" "/second" "apps" {} } }`,
		`"libraryfolders" { "1" "/first" "1" "/second" }`,
		`"libraryfolders" { "0" { "path" "/first" "apps" { "12345" "0" "12345" "1" } } }`,
		`"libraryfolders" { "0" { "path" "/first" "apps" { "12345" { "nested" "true" } } } }`,
		`"libraryfolders" { "0" { "path" "/first" "apps" "0" } }`,
		`"libraryfolders" { "0" "/first" } "unexpected"`,
		`"libraryfolders" { "0" "/first"`,
	} {
		if _, ok := steamIndexedLibraries([]byte(invalid), "12345"); ok {
			t.Fatalf("accepted malformed or conflicting library index %q", invalid)
		}
	}
	var oversized strings.Builder
	oversized.WriteString(`"libraryfolders" {`)
	for i := 0; i <= steamLibraryLimit; i++ {
		oversized.WriteString(strconv.Quote(strconv.Itoa(i)) + ` "/library" `)
	}
	oversized.WriteByte('}')
	if _, ok := steamIndexedLibraries([]byte(oversized.String()), "12345"); ok {
		t.Fatal("accepted an index over the library count limit")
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

func TestSteamCustomLibraryKeepsGameAndSavesOutOfTheReview(t *testing.T) {
	ctx := context.Background()
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	shortcut := catalogueBundle(t, applications, "Example Game.app", "com.example.steam-shortcut")
	executable := filepath.Join(shortcut, "Contents", "MacOS", "Example")
	writeSteamFixture(t, executable, "#!/bin/sh\n/usr/bin/open 'steam://run/12345'\n")
	if err := os.Chmod(executable, 0700); err != nil {
		t.Fatal(err)
	}
	defaultRoot := filepath.Join(home, "Library", "Application Support", "Steam")
	customRoot := filepath.Join(home, "Library", "Owned Games 東京")
	index := filepath.Join(defaultRoot, "steamapps", "libraryfolders.vdf")
	primary := filepath.Join(defaultRoot, "steamapps", "appmanifest_12345.acf")
	manifest := filepath.Join(customRoot, "steamapps", "appmanifest_12345.acf")
	game := filepath.Join(customRoot, "steamapps", "common", "Example Game")
	save := filepath.Join(game, "save.bin")
	wrapper := func(path, id string) string {
		return `"libraryfolders" { "1" { "path" ` + strconv.Quote(path) + ` "apps" { ` + strconv.Quote(id) + ` "12" } } }`
	}
	data := `"AppState" { "appid" "12345" "installdir" "Example Game" }`
	writeSteamFixture(t, index, wrapper(customRoot, "12345"))
	writeSteamFixture(t, manifest, data)
	writeSteamFixture(t, save, "fixture save")
	inspect := func() *Inspection {
		catalogue := relatedCatalogue(t, applications)
		inspection, err := InspectApplication(ctx, InspectionOptions{Home: home, Threads: 1}, relatedBundle(t, catalogue, shortcut), catalogue, nil)
		if err != nil {
			t.Fatal(err)
		}
		return inspection
	}
	assertShortcut := func(check, manifestPath, gamePath string) {
		t.Helper()
		got := inspect().Summary().SteamShortcut
		if got == nil || *got != (SteamShortcut{AppID: "12345", LibraryCheck: check, ManifestPath: manifestPath, GamePath: gamePath}) {
			t.Fatalf("Steam observation = %+v", got)
		}
	}
	assertShortcut("checked", manifest, game)
	check := inspect()
	for _, path := range []string{index, manifest, game, save} {
		if _, _, err := check.Selection([]string{shortcut, path}); err == nil {
			t.Fatalf("Steam location entered review: %s", path)
		}
	}
	if _, _, err := check.Selection([]string{shortcut}); err != nil {
		t.Fatal(err)
	}
	writeSteamFixture(t, primary, data)
	assertShortcut("multiple", "", "")
	if err := os.Remove(primary); err != nil {
		t.Fatal(err)
	}
	writeSteamFixture(t, index, wrapper(customRoot, "123456"))
	assertShortcut("checked", "", "")
	legacyRoot := filepath.Join(home, "Legacy Games")
	writeSteamFixture(t, index, `"libraryfolders" { "1" `+strconv.Quote(legacyRoot)+` }`)
	assertShortcut("partial", "", "")
	if err := os.MkdirAll(filepath.Join(legacyRoot, "steamapps"), 0700); err != nil {
		t.Fatal(err)
	}
	assertShortcut("checked", "", "")
	linked := filepath.Join(home, "Linked Games")
	if err := os.Symlink(customRoot, linked); err != nil {
		t.Fatal(err)
	}
	writeSteamFixture(t, index, wrapper(linked, "12345"))
	assertShortcut("partial", "", "")
	writeSteamFixture(t, index, wrapper(filepath.Join(home, "Library", "CloudStorage", "Offline"), "12345"))
	assertShortcut("partial", "", "")
	writeSteamFixture(t, index, wrapper(customRoot, "12345"))
	writeSteamFixture(t, manifest, strings.Replace(data, "12345", "98765", 1))
	assertShortcut("partial", "", "")
	if got, err := os.ReadFile(save); err != nil || string(got) != "fixture save" {
		t.Fatalf("saved bytes changed: %q %v", got, err)
	}
}

func writeSteamFixture(t *testing.T, path, data string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(data), 0600); err != nil {
		t.Fatal(err)
	}
}
