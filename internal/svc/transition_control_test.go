package svc

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"sync/atomic"
	"testing"

	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestLoadedJobAcceptsNumericAndOldStyleStringPIDs(t *testing.T) {
	for _, pid := range []string{`1234`, `"1234"`, `null`} {
		var job launchJob
		if err := json.Unmarshal([]byte(`{"Label":"com.doguyilmaz.ebb","PID":`+pid+`,"Program":"/bin/sh"}`), &job); err != nil {
			t.Fatal(err)
		}
		if pid != "null" && job.PID != 1234 {
			t.Fatal("old-style PID was lost")
		}
	}
	var job launchJob
	if err := json.Unmarshal([]byte(`{"PID":"not a pid"}`), &job); err == nil {
		t.Fatal("invalid PID accepted")
	}
}

func rpcFixture(t *testing.T, handler http.HandlerFunc) (*localTransitionControl, serviceTarget) {
	t.Helper()
	env, _ := fake(t)
	s := Service{Env: env, StateDir: sys.StateDir(env), UID: os.Getuid()}
	server := httptest.NewServer(handler)
	t.Cleanup(server.Close)
	parsed, _ := url.Parse(server.URL)
	port, _ := strconv.Atoi(parsed.Port())
	identity, present := sys.ProcessAt(os.Getpid())
	if !present {
		t.Skip("native process identity unavailable")
	}
	record := serviceRecord{PID: os.Getpid(), Port: port, Version: "0.8.7", Daemon: true, Instance: "owned-fixture"}
	if err := state.SaveJSON(filepath.Join(s.StateDir, "server.json"), record); err != nil {
		t.Fatal(err)
	}
	if err := state.WriteAtomic(filepath.Join(s.StateDir, "ui-token"), []byte("fixture-master-token-which-is-not-a-real-secret"), 0o600); err != nil {
		t.Fatal(err)
	}
	return &localTransitionControl{s: s}, serviceTarget{Loaded: true, Process: identity, Serving: true, Record: record}
}

func TestServiceControlAuthenticatesHandoffAndKeepsTicketsOutOfURLs(t *testing.T) {
	var requests atomic.Int32
	control, target := rpcFixture(t, func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer fixture-master-token-which-is-not-a-real-secret" || r.URL.RawQuery != "" {
			t.Error("handoff authentication or URL boundary changed")
		}
		requests.Add(1)
		w.Header().Set("Content-Type", "application/json")
		switch r.URL.Path {
		case "/api/v1/health":
			_, port, _ := net.SplitHostPort(r.Host)
			fmt.Fprintf(w, `{"ok":true,"port":%s,"capabilities":["service-transition-v1","idle-engine-handoff-v1"]}`, port)
		case "/api/v1/engine/handoff/prepare":
			fmt.Fprint(w, `{"ticket":"fixture-ticket"}`)
		default:
			var body map[string]string
			json.NewDecoder(r.Body).Decode(&body)
			if body["ticket"] != "fixture-ticket" {
				t.Error("ticket not submitted in body")
			}
			w.WriteHeader(204)
		}
	})
	ticket, err := control.prepare(context.Background(), target)
	if err != nil || ticket != "fixture-ticket" {
		t.Fatalf("reservation failed: %v", err)
	}
	if err := control.abort(context.Background(), target, "fixture-ticket"); err != nil {
		t.Fatal(err)
	}
	if err := control.commit(context.Background(), target, "fixture-ticket"); err != nil {
		t.Fatal(err)
	}
	if requests.Load() != 4 {
		t.Fatal("handoff requests did not reach fixture")
	}
}

func TestServiceControlRefusesChangedDiscoveryBeforeSendingCredentials(t *testing.T) {
	var called atomic.Bool
	control, target := rpcFixture(t, func(http.ResponseWriter, *http.Request) { called.Store(true) })
	changed := target.Record
	changed.Instance = "different-owner"
	if err := state.SaveJSON(filepath.Join(control.s.StateDir, "server.json"), changed); err != nil {
		t.Fatal(err)
	}
	if err := control.commit(context.Background(), target, "fixture-ticket"); err == nil || called.Load() {
		t.Fatal("changed engine received credentials")
	}
}

func TestServiceControlDoesNotFollowRedirectsWithTheMasterToken(t *testing.T) {
	var forwarded atomic.Bool
	destination := httptest.NewServer(http.HandlerFunc(func(http.ResponseWriter, *http.Request) { forwarded.Store(true) }))
	defer destination.Close()
	control, target := rpcFixture(t, func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, destination.URL, http.StatusTemporaryRedirect)
	})
	if err := control.commit(context.Background(), target, "fixture-ticket"); err == nil || forwarded.Load() {
		t.Fatal("handoff followed a redirect")
	}
}

func TestAnOlderServiceWhoseAppWasReplacedStillNeedsToBeStoppedByHand(t *testing.T) {
	env, _ := fake(t)
	listing := fmt.Sprintf("{\n\t\"Label\" = \"com.doguyilmaz.ebb\";\n\t\"PID\" = %d;\n\t\"Program\" = \"%s\";\n};\n", os.Getpid(), filepath.Join(t.TempDir(), "ebb.app", "Contents", "MacOS", "ebb"))
	env.RunFn = func(_ string, name string, args ...string) ([]byte, error) { return []byte(listing), nil }
	s := Service{Env: env, StateDir: sys.StateDir(env), UID: os.Getuid()}
	if _, present := sys.ProcessAt(os.Getpid()); !present {
		t.Skip("native process identity unavailable")
	}
	if err := state.SaveJSON(statusPath(s.StateDir), map[string]any{"pid": os.Getpid(), "running": true}); err != nil {
		t.Fatal(err)
	}
	if _, err := (&localTransitionControl{s: s}).inspect(context.Background()); !errors.Is(err, ErrLegacyChange) {
		t.Fatalf("an older service with a replaced app was not recognised: %v", err)
	}
	if err := state.SaveJSON(statusPath(s.StateDir), map[string]any{"pid": os.Getpid(), "capabilities": []string{state.ServiceTransitionCapability}}); err != nil {
		t.Fatal(err)
	}
	if _, err := (&localTransitionControl{s: s}).inspect(context.Background()); err == nil || errors.Is(err, ErrLegacyChange) {
		t.Fatalf("a current service with a mismatched program was treated as older: %v", err)
	}
}

func TestAServiceWhoseAppWasReplacedOnDiskCanStillBeChanged(t *testing.T) {
	env, _ := fake(t)
	program := filepath.Join(t.TempDir(), "ebb.app", "Contents", "Helpers", "ebb")
	listing := fmt.Sprintf("{\n\t\"Label\" = \"com.doguyilmaz.ebb\";\n\t\"PID\" = %d;\n\t\"Program\" = \"%s\";\n};\n", os.Getpid(), program)
	env.RunFn = func(_ string, name string, args ...string) ([]byte, error) { return []byte(listing), nil }
	s := Service{Env: env, StateDir: sys.StateDir(env), UID: os.Getuid()}
	if _, present := sys.ProcessAt(os.Getpid()); !present {
		t.Skip("native process identity unavailable")
	}
	record := map[string]any{"pid": os.Getpid(), "exe": program, "waiting": true, "capabilities": []string{state.ServiceTransitionCapability}}
	if err := state.SaveJSON(statusPath(s.StateDir), record); err != nil {
		t.Fatal(err)
	}
	if target, err := (&localTransitionControl{s: s}).inspect(context.Background()); err != nil || target.Process.PID != os.Getpid() {
		t.Fatalf("a service whose app was replaced could not be inspected: %v", err)
	}
	record["exe"] = filepath.Join(t.TempDir(), "other")
	if err := state.SaveJSON(statusPath(s.StateDir), record); err != nil {
		t.Fatal(err)
	}
	if _, err := (&localTransitionControl{s: s}).inspect(context.Background()); err == nil {
		t.Fatal("a service record naming another program was trusted")
	}
}
