package daemon

import (
	"context"
	"net"
	"net/http"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/server"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestRunWaitsForAnInFlightCleanupToBeLogged(t *testing.T) {
	a, env, _, root := sandbox(t)
	entered, release := make(chan struct{}), make(chan struct{})
	var once sync.Once
	unblock := func() { once.Do(func() { close(release) }) }
	defer unblock()
	env.Bins = map[string]string{"fixture": "/fixture/bin"}
	env.RunFn = func(_ string, name string, _ ...string) ([]byte, error) {
		if name != "fixture" {
			return nil, sys.ErrSandbox
		}
		close(entered)
		// Model an item already in hand. No external command is executed.
		<-release
		return nil, nil
	}
	r, err := a.Scan(context.Background(), app.ScanOptions{Root: root, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	r.Findings = []finding.Finding{{ID: "shutdown-fixture", Safety: finding.Regenerable,
		Targets: []finding.Target{{Path: filepath.Join(root, "docs", "a.txt"), Bytes: 4096}},
		Actions: []finding.Action{{Kind: "command", Argv: []string{"fixture"}, Requires: "fixture"}}}}
	p, err := a.Plan(clean.Request{FindingIDs: []string{"shutdown-fixture"}, Source: "ui"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(p.ID); err != nil {
		t.Fatal(err)
	}
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	port := listener.Addr().(*net.TCPAddr).Port
	listener.Close()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	stopped := make(chan error, 1)
	go func() { stopped <- Run(ctx, a, Options{Version: "test", Port: port, Every: time.Hour}) }()
	var status server.Status
	for deadline := time.Now().Add(5 * time.Second); ; time.Sleep(10 * time.Millisecond) {
		var live bool
		status, live = server.Live(env)
		if live {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("owned daemon did not become ready")
		}
	}
	token, err := server.LoadOrCreateToken(env)
	if err != nil {
		t.Fatal(err)
	}
	requestDone := make(chan struct{})
	go func() {
		defer close(requestDone)
		req, _ := http.NewRequest("POST", status.URL()+"/api/v1/plans/"+p.ID+"/execute", strings.NewReader("{}"))
		req.Header.Set("Authorization", "Bearer "+token)
		response, err := (&http.Client{Timeout: 5 * time.Second}).Do(req)
		if err == nil {
			response.Body.Close()
		}
	}()
	select {
	case <-entered:
	case <-time.After(5 * time.Second):
		t.Fatal("owned cleanup did not enter the fixture item")
	}
	cancel()
	returned := false
	select {
	case err := <-stopped:
		returned = true
		t.Errorf("daemon returned before its in-flight cleanup completed and was logged: %v", err)
	case <-time.After(100 * time.Millisecond):
	}
	unblock()
	select {
	case <-requestDone:
	case <-time.After(5 * time.Second):
		t.Fatal("cleanup request did not finish")
	}
	if !returned {
		select {
		case err := <-stopped:
			if err != nil {
				t.Fatal(err)
			}
		case <-time.After(5 * time.Second):
			t.Fatal("daemon did not stop after cleanup completion")
		}
	}
	ops, err := a.Ops(0)
	if err != nil || len(ops) != 1 || ops[0].Result != "done" {
		t.Fatalf("completed item was not logged: %+v, %v", ops, err)
	}
}
