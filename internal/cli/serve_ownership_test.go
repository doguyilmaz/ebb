package cli

import (
	"bytes"
	"context"
	"net"
	"strings"
	"testing"
	"time"

	"github.com/spf13/cobra"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/server"
	"github.com/doguyilmaz/ebb/internal/server/assets"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestFailedServeKeepsTheRunningEngineDiscoveryRecord(t *testing.T) {
	home := t.TempDir()
	env := &sys.Fake{HomeDir: home, GOOS: "darwin", Time: time.Now(), Envs: map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"}}
	a, err := app.New(env)
	if err != nil {
		t.Fatal(err)
	}
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	port := listener.Addr().(*net.TCPAddr).Port
	listener.Close()
	ctx, cancel := context.WithCancel(context.Background())
	command := &cobra.Command{}
	command.SetContext(ctx)
	ready, stopped := make(chan string), make(chan error, 1)
	go func() { stopped <- serveHere(command, a, port, func(url string) { ready <- url }) }()
	url := <-ready
	t.Cleanup(func() { cancel(); <-stopped })
	before, live := server.Live(env)
	if !live || before.Port != port {
		t.Fatal("first server did not publish discovery")
	}
	if before.APIOnly != assets.Native || strings.Contains(url, "#token=") == assets.Native {
		t.Fatal("discovery and readiness must match the running engine's web capability")
	}
	other, err := app.New(env)
	if err != nil {
		t.Fatal(err)
	}
	failed := &cobra.Command{}
	failed.SetContext(context.Background())
	if err := serveHere(failed, other, port, nil); err == nil {
		t.Fatal("second listener unexpectedly succeeded")
	}
	if after, live := server.Live(env); !live || after != before {
		t.Fatal("failed startup removed the running engine's discovery record")
	}
}

func TestEngineStartupContentionUsesATemporaryExitStatus(t *testing.T) {
	home := t.TempDir()
	t.Setenv(sys.HomeEnv, home)
	t.Setenv(sys.SandboxEnv, "1")
	owner, err := server.OpenEngine(sys.Real())
	if err != nil {
		t.Fatal(err)
	}
	defer owner.Close()
	var output, diagnostics bytes.Buffer
	if code := Main([]string{"serve"}, &output, &diagnostics); code != 75 {
		t.Fatalf("competing startup returned %d instead of temporary contention", code)
	}
}
