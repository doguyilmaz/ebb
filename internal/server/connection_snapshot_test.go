package server

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"reflect"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/dupes"
)

func TestConnectionSnapshotIsOptInAndMatchesDiscovery(t *testing.T) {
	c, _ := scanned(t)
	for _, query := range []string{"", "?connection=0", "?connection=true"} {
		var status map[string]json.RawMessage
		if code, _ := c.get("/api/v1/status"+query, &status); code != 200 {
			t.Fatalf("ordinary status: %d", code)
		}
		if _, ok := status["connection"]; ok {
			t.Fatalf("ordinary status changed for query %q", query)
		}
	}
	var status struct {
		Connection *struct {
			Capabilities []string            `json:"capabilities"`
			Duplicates   api.DuplicatesState `json:"duplicates"`
		} `json:"connection"`
	}
	if code, _ := c.get("/api/v1/status?connection=1", &status); code != 200 || status.Connection == nil {
		t.Fatalf("connection snapshot absent: %d %+v", code, status)
	}
	var health api.Health
	if code, _ := c.get("/api/v1/health", &health); code != 200 {
		t.Fatalf("health: %d", code)
	}
	if !reflect.DeepEqual(status.Connection.Capabilities, health.Capabilities) || !reflect.DeepEqual(status.Connection.Duplicates, c.app.DuplicateActivity()) {
		t.Fatal("connection snapshot differs from existing metadata")
	}
}

func TestConnectionSnapshotRetainsStatusAuthentication(t *testing.T) {
	c := newClient(t)
	for _, headers := range []map[string]string{nil, {"Authorization": "Bearer wrong"}} {
		if response := c.req("GET", "/api/v1/status?connection=1", headers); response.StatusCode != 401 {
			t.Fatalf("status metadata without authentication: %d", response.StatusCode)
		}
	}
}

func TestConnectionSnapshotDoesNotLoadOrObserveSavedDuplicateResults(t *testing.T) {
	c, root := scanned(t)
	var notifications atomic.Int32
	c.app.SetExternalDuplicatesReloadHandler(func() { notifications.Add(1) })
	terminal, err := app.New(c.app.Env)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { <-terminal.BeginShutdown() }()
	for range 2 {
		if _, err := terminal.FindDuplicates(context.Background(), root, 0, nil); err != nil {
			t.Fatal(err)
		}
		var status map[string]json.RawMessage
		if code, _ := c.get("/api/v1/status?connection=1", &status); code != 200 {
			t.Fatalf("connection status: %d", code)
		}
		var connection struct{ Duplicates map[string]json.RawMessage }
		if err := json.Unmarshal(status["connection"], &connection); err != nil {
			t.Fatal(err)
		}
		if _, ok := connection.Duplicates["result"]; ok {
			t.Fatal("startup metadata must not carry saved results")
		}
	}
	if notifications.Load() != 0 {
		t.Fatal("startup metadata subscribed to or loaded external duplicate results")
	}
	if _, err := os.Stat(filepath.Join(c.app.Env.Home(), ".local", "state", "ebb", "duplicates.json")); err != nil {
		t.Fatal("the saved duplicate fixture disappeared", err)
	}
}

func TestConnectionSnapshotReportsAnActiveSearchWithoutItsSavedGroups(t *testing.T) {
	c, root := scanned(t)
	if err := os.WriteFile(filepath.Join(root, "copy.bin"), make([]byte, 3<<20), 0o644); err != nil {
		t.Fatal(err)
	}
	if _, err := c.app.Scan(context.Background(), app.ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	entered, release, done := make(chan struct{}), make(chan struct{}), make(chan struct{})
	var enteredOnce, releaseOnce sync.Once
	resume := func() { releaseOnce.Do(func() { close(release) }) }
	if err := c.app.StartDuplicates(root, 0, func(dupes.Progress) {
		enteredOnce.Do(func() { close(entered); <-release })
	}, func(*dupes.Result, error) { close(done) }); err != nil {
		t.Fatal(err)
	}
	defer func() { resume(); <-done; <-c.app.BeginShutdown() }()
	select {
	case <-entered:
	case <-time.After(2 * time.Second):
		t.Fatal("fixture search did not publish progress")
	}
	var status struct {
		Connection *struct{ Duplicates map[string]json.RawMessage }
	}
	if code, _ := c.get("/api/v1/status?connection=1", &status); code != 200 || status.Connection == nil {
		t.Fatalf("active connection snapshot absent: %d", code)
	}
	activity := status.Connection.Duplicates
	if string(activity["running"]) != "true" || string(activity["progress"]) == "null" {
		t.Fatalf("active search metadata missing: %s", activity)
	}
	if _, ok := activity["result"]; ok {
		t.Fatal("active connection snapshot carried saved result groups")
	}
}

func TestConnectionSnapshotDoesNotRefreshAnAlreadyObservedDuplicateCache(t *testing.T) {
	c, root := scanned(t)
	_ = c.app.Duplicates() // Another existing window has already opened this page.
	var notifications atomic.Int32
	c.app.SetExternalDuplicatesReloadHandler(func() { notifications.Add(1) })
	terminal, err := app.New(c.app.Env)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { <-terminal.BeginShutdown() }()
	if _, err := terminal.FindDuplicates(context.Background(), root, 0, nil); err != nil {
		t.Fatal(err)
	}
	if code, _ := c.get("/api/v1/status?connection=1", nil); code != 200 {
		t.Fatalf("connection metadata: %d", code)
	}
	if notifications.Load() != 0 {
		t.Fatal("initial connection refreshed the already-observed saved duplicate cache")
	}
	if code, _ := c.get("/api/v1/status", nil); code != 200 || notifications.Load() != 1 {
		t.Fatalf("ordinary status lost its existing refresh heartbeat: code=%d notifications=%d", code, notifications.Load())
	}
}
