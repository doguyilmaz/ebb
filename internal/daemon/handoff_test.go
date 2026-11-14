package daemon

import (
	"context"
	"encoding/json"
	"net"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/server"
	"github.com/doguyilmaz/ebb/internal/svc"
)

func TestDaemonHandoffReturnsNormallyWithoutAnOutsideSignal(t *testing.T) {
	a, env, _, _ := sandbox(t)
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
			t.Fatal("fixture daemon did not serve")
		}
	}
	token, err := server.LoadOrCreateToken(env)
	if err != nil {
		t.Fatal(err)
	}
	client := &http.Client{Timeout: 5 * time.Second}
	post := func(path, body string, target any) int {
		t.Helper()
		request, _ := http.NewRequest("POST", status.URL()+"/api/v1/engine/handoff/"+path, strings.NewReader(body))
		request.Header.Set("Authorization", "Bearer "+token)
		response, err := client.Do(request)
		if err != nil {
			t.Fatal(err)
		}
		defer response.Body.Close()
		if err := json.NewDecoder(response.Body).Decode(target); err != nil {
			t.Fatal(err)
		}
		return response.StatusCode
	}
	var ticket app.HandoffTicket
	if code := post("prepare", `{}`, &ticket); code != 200 {
		t.Fatalf("prepare: %d", code)
	}
	request, _ := json.Marshal(map[string]string{"ticket": ticket.Ticket})
	var result map[string]bool
	if code := post("commit", string(request), &result); code != 202 || !result["stopping"] {
		t.Fatalf("commit: %d", code)
	}
	select {
	case err := <-stopped:
		if err != nil {
			t.Fatal(err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("handoff did not finish the daemon owner")
	}
	if ctx.Err() != nil {
		t.Fatal("handoff depended on an outside cancellation")
	}
	if _, live := server.Live(env); live || svc.Local(env).Read().Running {
		t.Fatal("committed daemon retained its live status")
	}
}
