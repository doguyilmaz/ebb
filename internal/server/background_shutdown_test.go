package server

import (
	"context"
	"net/http"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/app"
)

func TestServeWaitsForABackgroundCompletionCallback(t *testing.T) {
	c := newClient(t)
	entered, release := make(chan struct{}), make(chan struct{})
	var once sync.Once
	unblock := func() { once.Do(func() { close(release) }) }
	defer unblock()
	if err := c.app.StartScan(app.ScanOptions{Root: c.app.Env.Home(), Full: true}, nil, func(_ *app.ScanResult, _ error) {
		close(entered)
		<-release
	}); err != nil {
		t.Fatal(err)
	}
	select {
	case <-entered:
	case <-time.After(5 * time.Second):
		t.Fatal("background callback did not start")
	}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	ready, stopped := make(chan struct{}), make(chan error, 1)
	go func() { stopped <- Serve(ctx, c.s, "127.0.0.1:0", func(string) { close(ready) }) }()
	<-ready
	cancel()
	select {
	case err := <-stopped:
		t.Fatalf("server returned while a background callback was still running: %v", err)
	case <-time.After(50 * time.Millisecond):
	}
	unblock()
	select {
	case err := <-stopped:
		if err != nil {
			t.Fatal(err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("server did not stop after the callback")
	}
}

func TestClosingEngineRejectsNewScansWithAnExplicitStatus(t *testing.T) {
	c := newClient(t)
	<-c.app.BeginShutdown()
	status, body := c.post("/api/v1/scans", `{}`, true, "")
	if status != http.StatusServiceUnavailable || body["code"] != "engine-stopping" || !strings.Contains(body["error"].(string), "closing") {
		t.Fatalf("closing engine response: %d %+v", status, body)
	}
}
