//go:build darwin && cgo

package apps

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/sys"
)

func absentFixture(t testing.TB) (*sys.Fake, PresenceObservation, string, string) {
	t.Helper()
	home := t.TempDir()
	root := filepath.Join(home, "Applications")
	app := catalogueBundle(t, root, "Studio.app", "org.example.Studio")
	observation := presenceSnapshot(t, presenceCatalogue(t, CatalogueSource{Directories: []string{root}}))
	trash := filepath.Join(home, ".Trash")
	if err := os.Mkdir(trash, 0o700); err != nil {
		t.Fatal(err)
	}
	moved := filepath.Join(trash, "Studio.app")
	if err := os.Rename(app, moved); err != nil {
		t.Fatal(err)
	}
	env := &sys.Fake{HomeDir: home, GOOS: "darwin", ApplicationLocationsFn: func(context.Context, string) ([]string, error) { return []string{}, nil }}
	return env, observation, app, moved
}

func TestAbsentApplicationFreshChecksIgnoreVerifiedOldNamespaceAndOwnedTrash(t *testing.T) {
	env, observation, path, trash := absentFixture(t)
	env.ApplicationLocationsFn = func(context.Context, string) ([]string, error) {
		return []string{path, filepath.Join(path, "Contents/Helpers/Old.app"), trash}, nil
	}
	verified, current, err := observation.VerifyAbsent(context.Background(), env)
	if err != nil || !current.Complete || verified.Application().Path != path {
		t.Fatalf("fresh absence: %+v %v", current.Issues, err)
	}
	if err := verified.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(filepath.Dir(path), "ordinary-sibling"), []byte("unrelated"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := verified.Revalidate(context.Background()); err != nil {
		t.Fatal("unrelated sibling invalidated namespace proof", err)
	}
	encoded, err := json.Marshal(verified)
	if err != nil {
		t.Fatal(err)
	}
	var fromClient AbsentApplication
	if err := json.Unmarshal(encoded, &fromClient); err != nil {
		t.Fatal(err)
	}
	if err := fromClient.Revalidate(context.Background()); !errors.Is(err, ErrAppAbsenceUnknown) {
		t.Fatal("JSON minted absence evidence", err)
	}
	catalogueBundle(t, filepath.Dir(path), filepath.Base(path), "org.example.Studio")
	if err := verified.CheckLocation(context.Background()); !errors.Is(err, ErrAppPresent) {
		t.Fatal("same-version reinstall kept old absence", err)
	}
}

func TestAbsentApplicationBlocksKnownCopiesUnknownProvidersAndRunningTrashApps(t *testing.T) {
	for _, kind := range []string{"known-copy", "unavailable-copy", "query-unavailable", "running-old", "running-copy", "process-unavailable", "invalid-process", "trash-alias"} {
		t.Run(kind, func(t *testing.T) {
			env, observation, path, trash := absentFixture(t)
			outside := catalogueBundle(t, t.TempDir(), "Other.app", "org.example.Studio")
			switch kind {
			case "known-copy":
				env.ApplicationLocationsFn = func(context.Context, string) ([]string, error) { return []string{outside}, nil }
			case "unavailable-copy":
				env.ApplicationLocationsFn = func(context.Context, string) ([]string, error) {
					return []string{filepath.Join(t.TempDir(), "Unavailable.app")}, nil
				}
			case "query-unavailable":
				env.ApplicationLocationsFn = nil
			case "running-old":
				env.ProcessesFn = func(context.Context) ([]sys.ProcessIdentity, error) {
					return []sys.ProcessIdentity{{Executable: filepath.Join(trash, "Contents/MacOS/Studio")}}, nil
				}
			case "running-copy":
				env.ProcessesFn = func(context.Context) ([]sys.ProcessIdentity, error) {
					return []sys.ProcessIdentity{{Executable: filepath.Join(outside, "Contents/MacOS/Studio")}}, nil
				}
			case "process-unavailable":
				env.ProcessesFn = func(context.Context) ([]sys.ProcessIdentity, error) { return nil, errors.New("unknown processes") }
			case "invalid-process":
				env.ProcessesFn = func(context.Context) ([]sys.ProcessIdentity, error) {
					return []sys.ProcessIdentity{{Executable: "relative"}}, nil
				}
			case "trash-alias":
				alias := filepath.Join(filepath.Dir(trash), "Alias")
				if err := os.Symlink(filepath.Dir(outside), alias); err != nil {
					t.Fatal(err)
				}
				env.ApplicationLocationsFn = func(context.Context, string) ([]string, error) {
					return []string{filepath.Join(alias, filepath.Base(outside))}, nil
				}
			}
			_, _, err := observation.VerifyAbsent(context.Background(), env)
			if err == nil {
				t.Fatal("uncertain/present app became absent", path)
			}
			if (kind == "running-old" || kind == "running-copy") && !strings.Contains(err.Error(), "Quit ") {
				t.Fatal("running app was not identified", err)
			}
		})
	}
}

func TestAbsentApplicationChangedParentsAndCataloguesRetireEvidence(t *testing.T) {
	env, observation, path, _ := absentFixture(t)
	proof, _, err := observation.VerifyAbsent(context.Background(), env)
	if err != nil {
		t.Fatal(err)
	}
	catalogueBundle(t, filepath.Dir(path), "Different.app", "org.example.Different")
	if err := proof.Revalidate(context.Background()); err == nil {
		t.Fatal("changed catalogue retained absence evidence")
	}
	parent := filepath.Dir(path)
	if err := os.Rename(parent, parent+".old"); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(parent, 0o700); err != nil {
		t.Fatal(err)
	}
	if err := proof.CheckLocation(context.Background()); !errors.Is(err, ErrAppAbsenceUnknown) {
		t.Fatal("replaced parent retained evidence", err)
	}
	if _, _, err := observation.VerifyAbsent(context.Background(), env); !errors.Is(err, ErrAppAbsenceUnknown) {
		t.Fatal("missing old parent became uninstallation", err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, _, err := observation.VerifyAbsent(ctx, env); !errors.Is(err, context.Canceled) {
		t.Fatal("cancelled verification admitted", err)
	}
}

func TestAbsentApplicationMatchesUnknownProcessContainersPerIdentityAndName(t *testing.T) {
	for _, kind := range []string{"unrelated-unknown", "matching-name-unknown", "verified-other", "verified-match", "second-pid-match"} {
		t.Run(kind, func(t *testing.T) {
			env, observation, _, _ := absentFixture(t)
			container := "UnrelatedHelper.app"
			if kind == "matching-name-unknown" {
				container = "Studio.app"
			}
			executable := filepath.Join(t.TempDir(), container, "Contents/MacOS/Example") // shared executable names do not establish ownership
			list := []sys.ProcessIdentity{{PID: 101, Started: 1, UID: 501, Executable: executable}}
			if kind == "second-pid-match" {
				list = append(list, sys.ProcessIdentity{PID: 102, Started: 2, UID: 501, Executable: executable})
			}
			env.ProcessesFn = func(context.Context) ([]sys.ProcessIdentity, error) { return list, nil }
			if kind == "verified-other" || kind == "verified-match" || kind == "second-pid-match" {
				env.ProcessApplicationIdentifierFn = func(_ context.Context, p sys.ProcessIdentity) (string, error) {
					if kind == "verified-match" || p.PID == 102 {
						return "org.example.Studio", nil
					}
					return "org.example.Other", nil
				}
			}
			_, _, err := observation.VerifyAbsent(context.Background(), env)
			if (err == nil) != (kind == "unrelated-unknown" || kind == "verified-other") {
				t.Fatalf("process association %s: %v", kind, err)
			}
		})
	}
}
