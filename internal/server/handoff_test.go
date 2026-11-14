package server

import (
	"context"
	"encoding/json"
	"io"
	"net"
	"net/http"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
)

func TestPreparedHandoffRefusesMutationsAndKeepsReadAccess(t *testing.T) {
	c, _ := scanned(t)
	t.Cleanup(func() { <-c.app.BeginShutdown() })
	var health api.Health
	if code, _ := c.get("/api/v1/health", &health); code != 200 || !slices.Contains(health.Capabilities, "idle-engine-handoff-v1") {
		t.Fatal("handoff capability missing")
	}
	status, body := c.post("/api/v1/engine/handoff/prepare", "", true, `{}`)
	if status != 200 || body["ticket"] == "" {
		t.Fatalf("prepare: %d %+v", status, body)
	}
	ticket := body["ticket"].(string)
	for _, path := range []string{"/scans", "/duplicates", "/plans", "/plans/unknown/approve", "/plans/unknown/execute", "/ops/unknown/undo"} {
		if status, body := c.post("/api/v1"+path, "", true, `{}`); status != 409 || body["code"] != "engine-handoff" {
			t.Errorf("%s escaped reservation: %d %+v", path, status, body)
		}
	}
	var current api.Status
	if status, _ := c.get("/api/v1/status", &current); status != 200 || current.Last == nil {
		t.Fatal("prepared engine hid completed results")
	}
	if status, body := c.post("/api/v1/engine/handoff/abort", "", true, `{"ticket":"wrong"}`); status != 410 || body["code"] != "handoff-expired" {
		t.Fatalf("wrong abort: %d %+v", status, body)
	}
	payload, _ := json.Marshal(map[string]string{"ticket": ticket})
	if status, _ := c.post("/api/v1/engine/handoff/abort", "", true, string(payload)); status != http.StatusNoContent {
		t.Fatal("valid abort refused")
	}
	if status, body := c.post("/api/v1/scans", "", true, `{"full":true}`); status != 202 {
		t.Fatalf("abort did not reopen scan: %d %+v", status, body)
	}
}

func TestHandoffRefusesAndRetainsANativeReview(t *testing.T) {
	c, root := scanned(t)
	status, plan := c.post("/api/v1/plans", "", true, `{"paths":["`+root+`/a/big.bin"],"source":"ui"}`)
	if status != 200 {
		t.Fatalf("fixture review: %d %+v", status, plan)
	}
	if status, body := c.post("/api/v1/engine/handoff/prepare", "", true, `{}`); status != 409 || body["code"] != "pending-reviews" {
		t.Fatalf("review was ignored: %d %+v", status, body)
	}
	var retained map[string]any
	if status, _ := c.get("/api/v1/plans/"+plan["id"].(string), &retained); status != 200 || retained["id"] != plan["id"] {
		t.Fatal("prepare discarded the review")
	}
}

func TestCommitHandoffRepliesAndStopsTheOwnedServerWithoutExternalCancellation(t *testing.T) {
	c := newClient(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	ready, stopped := make(chan string, 1), make(chan error, 1)
	go func() {
		stopped <- Serve(ctx, c.s, "127.0.0.1:0", func(raw string) { ready <- strings.Split(raw, "/#")[0] })
	}()
	base := <-ready
	client := &http.Client{Timeout: 5 * time.Second}
	post := func(path string, body any, target any) int {
		t.Helper()
		data, _ := json.Marshal(body)
		r, _ := http.NewRequest("POST", base+"/api/v1/engine/handoff/"+path, strings.NewReader(string(data)))
		r.Header.Set("Authorization", "Bearer secret")
		response, err := client.Do(r)
		if err != nil {
			t.Fatal(err)
		}
		defer response.Body.Close()
		if target != nil {
			if err := json.NewDecoder(response.Body).Decode(target); err != nil {
				t.Fatal(err)
			}
		} else {
			io.Copy(io.Discard, response.Body)
		}
		return response.StatusCode
	}
	var ticket app.HandoffTicket
	if post("prepare", struct{}{}, &ticket) != 200 {
		t.Fatal("prepare failed")
	}
	var acknowledged map[string]bool
	if post("commit", map[string]string{"ticket": ticket.Ticket}, &acknowledged) != 202 || !acknowledged["stopping"] {
		t.Fatal("commit did not deliver its acknowledgement")
	}
	select {
	case err := <-stopped:
		if err != nil {
			t.Fatal(err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("committed server did not finish")
	}
	if ctx.Err() != nil {
		t.Fatal("handoff depended on outside cancellation")
	}
	address := strings.TrimPrefix(base, "http://")
	if connection, err := net.DialTimeout("tcp", address, time.Second); err == nil {
		connection.Close()
		t.Fatal("committed listener remained open")
	}
	other, err := app.New(c.app.Env)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := other.Scan(context.Background(), app.ScanOptions{Root: c.app.Env.Home(), Full: true}, nil); err != nil {
		t.Fatalf("new engine could not take work after commit: %v", err)
	}
}
