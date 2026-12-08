package server

import (
	"bytes"
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
)

func TestReferenceSearchAPIKeepsTheChosenFileAndPersistsOnlyItsGroup(t *testing.T) {
	c, home := cleanClient(t)
	scope := filepath.Join(home, "w")
	reference := filepath.Join(scope, "chosen.pdf")
	for _, name := range []string{"chosen.pdf", "copy.bin"} {
		if err := os.WriteFile(filepath.Join(scope, name), bytes.Repeat([]byte{7}, 2<<20), 0600); err != nil {
			t.Fatal(err)
		}
	}
	for _, name := range []string{"other-a", "other-b"} {
		if err := os.WriteFile(filepath.Join(scope, name), bytes.Repeat([]byte{9}, 2<<20), 0600); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := c.app.Scan(context.Background(), app.ScanOptions{Root: home, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	if !slices.Contains(engineCapabilities(), "duplicate-reference-search-v1") {
		t.Fatal("missing capability")
	}
	events := c.s.hub.subscribe()
	defer c.s.hub.unsubscribe(events)
	body, err := json.Marshal(api.DuplicatesRequest{Path: scope, ReferencePath: reference, MinSize: 100 << 20})
	if err != nil {
		t.Fatal(err)
	}
	if code, out := c.post("/api/v1/duplicates", "", true, string(body)); code != 202 {
		t.Fatalf("start: %d %v", code, out)
	}
	timeout := time.NewTimer(10 * time.Second)
	defer timeout.Stop()
wait:
	for {
		select {
		case event := <-events:
			if event.name == api.EventDupesDone {
				break wait
			}
		case <-timeout.C:
			t.Fatal("reference search did not finish")
		}
	}
	var state api.DuplicatesState
	if code, _ := c.get("/api/v1/duplicates", &state); code != 200 {
		t.Fatalf("state: %d", code)
	}
	result := state.Result
	if state.Running || state.Error != "" || result == nil || result.ReferencePath != reference || len(result.Groups) != 1 || result.Groups[0].Copies[0].Path != reference || len(result.Groups[0].Copies) != 2 {
		t.Fatalf("reference result: %+v / %+v", state, result)
	}
	restarted, err := app.New(c.app.Env)
	if err != nil {
		t.Fatal(err)
	}
	saved := restarted.Duplicates().Result
	if saved == nil || saved.ReferencePath != reference || len(saved.Groups) != 1 || saved.Groups[0].Copies[0].Path != reference {
		t.Fatalf("saved: %+v", saved)
	}
	for _, invalid := range []string{home, filepath.Join(home, "outside.bin")} {
		request, _ := json.Marshal(api.DuplicatesRequest{Path: scope, ReferencePath: invalid})
		if code, out := c.post("/api/v1/duplicates", "", true, string(request)); code != 400 {
			t.Fatalf("invalid: %d %v", code, out)
		}
		if shown := c.app.Duplicates(); shown.Running || shown.Result != result && (shown.Result == nil || !shown.Result.Time.Equal(result.Time)) {
			t.Fatalf("invalid request replaced result: %+v", shown)
		}
	}
	// A rejected reference must release the work lease, allowing another scan.
	if _, err := c.app.Scan(context.Background(), app.ScanOptions{Root: home, Full: true}, nil); err != nil {
		t.Fatalf("work lease leaked: %v", err)
	}
}
