package apps

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"golang.org/x/sys/unix"
)

func nativeHostFixture(t *testing.T) (string, string, string, string) {
	t.Helper()
	home, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	app := catalogueBundle(t, filepath.Join(home, "Applications"), "Notes Café.app", "com.example.Notes")
	program := filepath.Join(app, "Contents/MacOS/browser helper")
	put(t, program, 256)
	manifest := filepath.Join(home, nativeHostRegistries[0].relative, "unrelated.registration.json")
	writeNativeHostFixture(t, manifest, program)
	return home, app, program, manifest
}

func writeNativeHostFixture(t *testing.T, path, program string) {
	t.Helper()
	data, err := json.Marshal(map[string]any{"name": "unrelated.registration", "type": "stdio", "path": program, "allowed_origins": []string{"dummy-extension-origin"}})
	if err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, data, 0600); err != nil {
		t.Fatal(err)
	}
}

func TestNativeHostParserRejectsAmbiguityAndUnsafePaths(t *testing.T) {
	for _, input := range []string{
		`{"type":"stdio","path":"/A.app/helper","path":"/B.app/helper"}`,
		`{"type":"stdio","Path":"/A.app/helper"}`,
		`{"type":"stdio","path":"/A.app/helper","PATH":"/B.app/helper"}`,
		`{"type":"stdio","path":null}`, `{"type":"stdio","path":7}`,
		`{"type":"socket","path":"/A.app/helper"}`, `{"path":"/A.app/helper"}`,
		`{"type":"stdio","path":"relative"}`, `{"type":"stdio","path":"/A.app/../B"}`,
		`{"type":"stdio","path":"/A.app/a\u0000b"}`, `{"type":"stdio","path":"/A.app/a\nb"}`,
		`{"type":"stdio","path":"/A.app/helper"} {}`, `[]`, `null`,
	} {
		if _, err := nativeHostProgram([]byte(input)); err == nil {
			t.Fatalf("accepted %s", input)
		}
	}
	if _, err := nativeHostProgram([]byte(strings.Repeat(" ", nativeHostMaxBytes+1))); err == nil {
		t.Fatal("oversize input accepted")
	}
	program := "/Applications/Café \"quoted\".app/Contents/MacOS/host"
	data, _ := json.Marshal(map[string]any{"path": program, "type": "stdio", "ignored": map[string]string{"secret": "not retained"}})
	got, err := nativeHostProgram(data)
	if err != nil || got != program {
		t.Fatalf("unicode path: %q %v", got, err)
	}
}

func TestNativeHostDiscoveryBindsProgramAndNeverPublishesPrivateOrProfileData(t *testing.T) {
	home, app, program, manifest := nativeHostFixture(t)
	profile := filepath.Join(home, "Library/Application Support/Google/Chrome/Default/personal.json")
	put(t, profile, 120)
	writeNativeHostFixture(t, filepath.Join(filepath.Dir(manifest), "lookalike.json"), app+".other/helper")
	c := relatedCatalogue(t, filepath.Join(home, "Applications"))
	got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
	if err != nil {
		t.Fatal(err)
	}
	if !got.Complete || len(got.Locations) != 1 {
		t.Fatalf("unexpected discovery: %+v", got)
	}
	location := got.Locations[0]
	if location.Path != manifest || location.Relation != "native-host" || location.NativeHost == nil || location.NativeHost.Program != program || location.NativeHost.Browser != "Google Chrome" || location.Uncertain || location.Shared {
		t.Fatalf("relationship: %+v", location)
	}
	encoded, _ := json.Marshal(got)
	for _, secret := range []string{"dummy-extension-origin", "allowed_origins", "digest", "personal.json", "inode"} {
		if strings.Contains(string(encoded), secret) {
			t.Fatalf("leaked %s", secret)
		}
	}
	if err := got.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
}

func TestBrowserDiscoveryChecksDefaultRegistrationRoots(t *testing.T) {
	home, app, program, _ := nativeHostFixture(t)
	registrations := map[string]string{}
	for directory, browser := range map[string]string{
		"Microsoft Edge":                      "Microsoft Edge",
		"Microsoft Edge Beta":                 "Microsoft Edge Beta",
		"Microsoft Edge Dev":                  "Microsoft Edge Dev",
		"Microsoft Edge Canary":               "Microsoft Edge Canary",
		"Google/Chrome Beta":                  "Chrome Beta",
		"Google/Chrome Dev":                   "Chrome Dev",
		"Google/Chrome Canary":                "Chrome Canary",
		"BraveSoftware/Brave-Browser":         "Brave",
		"BraveSoftware/Brave-Browser-Beta":    "Brave Beta",
		"BraveSoftware/Brave-Browser-Nightly": "Brave Nightly",
		"Vivaldi":                             "Vivaldi",
	} {
		path := filepath.Join(home, "Library/Application Support", directory, "NativeMessagingHosts/example.json")
		writeNativeHostFixture(t, path, program)
		registrations[path] = browser
	}
	profile := filepath.Join(home, "Library/Application Support/BraveSoftware/Brave-Browser/Default/NativeMessagingHosts/private.json")
	writeNativeHostFixture(t, profile, program)
	catalogue := relatedCatalogue(t, filepath.Join(home, "Applications"))
	got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, catalogue, app), catalogue)
	if err != nil {
		t.Fatal(err)
	}
	for _, location := range got.Locations {
		if location.Path == profile {
			t.Fatal("profile contents must stay out of discovery")
		}
		if browser := registrations[location.Path]; browser != "" {
			if location.NativeHost == nil || location.NativeHost.Browser != browser || location.NativeHost.Program != program || location.Uncertain || location.Shared {
				t.Fatalf("incorrect registry result: %+v", location)
			}
			delete(registrations, location.Path)
		}
	}
	if len(registrations) != 0 {
		t.Fatalf("missing browser registries: %v", registrations)
	}
}

func TestNativeHostDiscoveryKeepsUnverifiedAndSharedPrograms(t *testing.T) {
	for _, change := range []string{"missing-program", "linked-program", "duplicate-app", "incomplete-catalogue"} {
		t.Run(change, func(t *testing.T) {
			home, app, program, manifest := nativeHostFixture(t)
			switch change {
			case "missing-program":
				if err := os.Remove(program); err != nil {
					t.Fatal(err)
				}
			case "linked-program":
				if err := os.Rename(program, program+".real"); err != nil {
					t.Fatal(err)
				}
				if err := os.Symlink(program+".real", program); err != nil {
					t.Fatal(err)
				}
			case "duplicate-app":
				catalogueBundle(t, filepath.Join(home, "Applications"), "Second.app", "com.example.Notes")
			case "incomplete-catalogue":
				if err := os.Mkdir(filepath.Join(home, "Applications", "Unreadable.app"), 0700); err != nil {
					t.Fatal(err)
				}
			}
			c := relatedCatalogue(t, filepath.Join(home, "Applications"))
			got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
			if err != nil {
				t.Fatal(err)
			}
			i := slices.IndexFunc(got.Locations, func(l RelatedLocation) bool { return l.Path == manifest })
			if i < 0 || (!got.Locations[i].Uncertain && !got.Locations[i].Shared) || got.Locations[i].KeptBecause == "" {
				t.Fatalf("unverified connection eligible: %+v", got)
			}
			match := got.Locations[i].OtherApplication
			if change == "duplicate-app" && (match == nil || filepath.Base(match.Path) != "Second.app" || match.Kind != "same-identifier") ||
				change != "duplicate-app" && match != nil {
				t.Fatalf("browser registration association: %+v", match)
			}
		})
	}
}

func TestNativeHostDiscoveryRefusesLinkedSpecialAndOversizedManifests(t *testing.T) {
	for _, change := range []string{"leaf-link", "ancestor-link", "directory", "fifo", "oversize", "duplicate-key", "hardlink"} {
		t.Run(change, func(t *testing.T) {
			home, app, program, manifest := nativeHostFixture(t)
			switch change {
			case "leaf-link":
				if err := os.Rename(manifest, manifest+".real"); err != nil {
					t.Fatal(err)
				}
				if err := os.Symlink(manifest+".real", manifest); err != nil {
					t.Fatal(err)
				}
			case "ancestor-link":
				parent := filepath.Dir(manifest)
				if err := os.Rename(parent, parent+".real"); err != nil {
					t.Fatal(err)
				}
				if err := os.Symlink(parent+".real", parent); err != nil {
					t.Fatal(err)
				}
			case "directory":
				if err := os.Remove(manifest); err != nil {
					t.Fatal(err)
				}
				if err := os.Mkdir(manifest, 0700); err != nil {
					t.Fatal(err)
				}
			case "fifo":
				if err := os.Remove(manifest); err != nil {
					t.Fatal(err)
				}
				if err := unix.Mkfifo(manifest, 0600); err != nil {
					t.Fatal(err)
				}
			case "oversize":
				put(t, manifest, nativeHostMaxBytes+1)
			case "duplicate-key":
				encoded, _ := json.Marshal(program)
				if err := os.WriteFile(manifest, []byte(`{"type":"stdio","path":`+string(encoded)+`,"path":`+string(encoded)+`}`), 0600); err != nil {
					t.Fatal(err)
				}
			case "hardlink":
				if err := os.Link(manifest, manifest+".second"); err != nil {
					t.Fatal(err)
				}
			}
			c := relatedCatalogue(t, filepath.Join(home, "Applications"))
			got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
			if err != nil {
				t.Fatal(err)
			}
			if got.Complete || len(got.Issues) == 0 || len(got.Locations) != 0 {
				t.Fatalf("unsafe manifest: %+v", got)
			}
		})
	}
}

func TestNativeHostLimitsStayPartialAndPreserveOtherRegistries(t *testing.T) {
	for _, limit := range []string{"entries", "bytes"} {
		t.Run(limit, func(t *testing.T) {
			home, app, program, manifest := nativeHostFixture(t)
			count := 257
			payload := []byte(`{}`)
			if limit == "bytes" {
				count = 70
				payload, _ = json.Marshal(map[string]any{"type": "stdio", "path": program, "description": strings.Repeat("x", 63000)})
			}
			for n := 0; n < count; n++ {
				if err := os.WriteFile(filepath.Join(filepath.Dir(manifest), fmt.Sprintf("%03d.json", n)), payload, 0600); err != nil {
					t.Fatal(err)
				}
			}
			c := relatedCatalogue(t, filepath.Join(home, "Applications"))
			got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
			if err != nil {
				t.Fatal(err)
			}
			if got.Complete || len(got.Issues) == 0 || len(got.Locations) > 256 {
				t.Fatalf("limits not reported: complete=%v issues=%d locations=%d", got.Complete, len(got.Issues), len(got.Locations))
			}
		})
	}
	// An unavailable source must not erase observations from another browser.
	home, app, program, manifest := nativeHostFixture(t)
	if err := os.RemoveAll(filepath.Dir(manifest)); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink("/does-not-exist", filepath.Dir(manifest)); err != nil {
		t.Fatal(err)
	}
	other := filepath.Join(home, nativeHostRegistries[3].relative, "connection.json")
	writeNativeHostFixture(t, other, program)
	c := relatedCatalogue(t, filepath.Join(home, "Applications"))
	got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
	if err != nil {
		t.Fatal(err)
	}
	if got.Complete || len(got.Locations) != 1 || got.Locations[0].Path != other || got.Locations[0].NativeHost.Browser != "Firefox" {
		t.Fatalf("lost readable source: %+v", got)
	}
}

func TestNativeHostProofRejectsChangedManifestTargetAndPublicReference(t *testing.T) {
	for _, change := range []string{"manifest-bytes", "program-bytes", "program-replacement", "registry-replacement", "public-program", "public-browser"} {
		t.Run(change, func(t *testing.T) {
			home, app, program, manifest := nativeHostFixture(t)
			c := relatedCatalogue(t, filepath.Join(home, "Applications"))
			got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
			if err != nil {
				t.Fatal(err)
			}
			switch change {
			case "manifest-bytes":
				f, err := os.OpenFile(manifest, os.O_APPEND|os.O_WRONLY, 0)
				if err != nil {
					t.Fatal(err)
				}
				_, err = f.WriteString(" ")
				f.Close()
				if err != nil {
					t.Fatal(err)
				}
			case "program-bytes":
				put(t, program, 512)
			case "program-replacement":
				if err := os.Remove(program); err != nil {
					t.Fatal(err)
				}
				put(t, program, 256)
			case "registry-replacement":
				parent := filepath.Dir(manifest)
				if err := os.Rename(parent, parent+".old"); err != nil {
					t.Fatal(err)
				}
				writeNativeHostFixture(t, manifest, program)
			case "public-program":
				got.Locations[0].NativeHost.Program = "/other"
			case "public-browser":
				got.Locations[0].NativeHost.Browser = "Other"
			}
			if err := got.Revalidate(context.Background()); err == nil {
				t.Fatalf("accepted %s", change)
			}
		})
	}
}
