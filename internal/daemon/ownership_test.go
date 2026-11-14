package daemon

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/server"
	"github.com/doguyilmaz/ebb/internal/svc"
)

func TestOnlyOneWaitingDaemonOwnsItsStatus(t *testing.T) {
	a, env, _, _ := sandbox(t)
	engine, err := server.OpenEngine(env)
	if err != nil {
		t.Fatal(err)
	}
	defer engine.Close()
	ctx, cancel := context.WithCancel(context.Background())
	stopped := make(chan error, 1)
	go func() { stopped <- Run(ctx, a, Options{Version: "first"}) }()
	t.Cleanup(func() { cancel(); <-stopped })
	service := svc.Local(env)
	for deadline := time.Now().Add(5 * time.Second); ; time.Sleep(10 * time.Millisecond) {
		if status := service.Read(); status.Running && status.Waiting {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("first daemon did not enter waiting state")
		}
	}
	other, err := app.New(env)
	if err != nil {
		t.Fatal(err)
	}
	if err := Run(context.Background(), other, Options{Version: "second"}); !errors.Is(err, ErrRunning) {
		t.Fatalf("second waiting daemon entered: %v", err)
	}
	if status := service.Read(); !status.Running || !status.Waiting {
		t.Fatal("losing daemon cleared the first daemon's status")
	}
}
