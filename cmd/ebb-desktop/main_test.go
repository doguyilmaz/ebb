//go:build ebb_desktop

package main

import (
	"context"
	"encoding/binary"
	"errors"
	"io"
	"net"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/server"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestLocalEngine(t *testing.T) {
	home := t.TempDir()
	env := &sys.Fake{HomeDir: home, GOOS: "darwin", Time: time.Now(),
		Envs:  map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"},
		RunFn: func(string, string, ...string) ([]byte, error) { return nil, sys.ErrSandbox }}
	owner, err := server.OpenEngine(env)
	if err != nil {
		t.Fatal(err)
	}
	defer owner.Close()
	a, err := app.New(env)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(t.Context())
	ready, done := make(chan struct{}), make(chan error, 1)
	go func() { done <- owner.RunDesktop(ctx, a, "0.2.1", func() { close(ready) }) }()
	defer cancel()
	select {
	case <-ready:
	case err := <-done:
		t.Fatalf("failed to start: %v", err)
	case <-time.After(5 * time.Second):
		t.Fatal("startup timeout")
	}
	var record server.Status
	file := filepath.Join(sys.StateDir(env), "server.json")
	if err := state.LoadJSON(file, &record); err != nil || !record.Desktop || record.Port != 0 || len(record.Instance) != 48 {
		t.Fatal("invalid desktop discovery")
	}
	if _, live := server.Live(env); live {
		t.Fatal("socket advertised as HTTP")
	}
	if other, err := server.OpenEngine(env); !errors.Is(err, server.ErrEngineOwned) {
		if other != nil {
			other.Close()
		}
		t.Fatal("second owner not rejected")
	}
	dir := "/tmp/ebb-" + record.Instance
	if info, err := os.Stat(dir); err != nil || info.Mode().Perm() != 0700 {
		t.Fatal("socket directory must be private")
	}
	dial := func() net.Conn {
		t.Helper()
		c, err := net.DialTimeout("unix", dir+"/engine", time.Second)
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { c.Close() })
		c.SetDeadline(time.Now().Add(3 * time.Second))
		return c
	}
	for _, tc := range []struct {
		name, token, line string
		status, kind      uint16
	}{
		{"wrong credential", "invalid", "GET /api/v1/health", 0, 0},
		{"health", owner.Token(), "GET /api/v1/health", 200, 0},
		{"escaped traversal", owner.Token(), "GET /api/v1/reviews/%2e%2e", 400, 0},
		{"encoded slash", owner.Token(), "GET /api/v1/reviews/a%2Fb", 400, 0},
		{"no pairing", owner.Token(), "POST /api/v1/pair", 404, 0},
		{"no handoff", owner.Token(), "POST /api/v1/handoff", 404, 0},
		{"no browser", owner.Token(), "GET /", 400, 0},
		{"search", owner.Token(), "GET /api/v1/search", 200, 3},
	} {
		t.Run(tc.name, func(t *testing.T) {
			c := dial()
			defer c.Close()
			data := []byte(tc.token + "\n" + tc.line + "\n")
			header := binary.LittleEndian.AppendUint32([]byte("EBB1"), uint32(len(data)))
			if _, err := c.Write(append(header, data...)); err != nil {
				t.Fatal(err)
			}
			_, err := io.ReadFull(c, header)
			if tc.status == 0 {
				if !errors.Is(err, io.EOF) {
					t.Fatal("wrong credential did not close the connection")
				}
				return
			}
			if err != nil || binary.LittleEndian.Uint16(header[4:]) != tc.status || binary.LittleEndian.Uint16(header[6:]) != tc.kind {
				t.Fatalf("unexpected response header %x: %v", header, err)
			}
			if _, err := io.CopyN(io.Discard, c, int64(binary.LittleEndian.Uint32(header))); err != nil {
				t.Fatal(err)
			}
		})
	}
	idle := dial()
	defer idle.Close()
	cancel()
	select {
	case err := <-done:
		if err != nil {
			t.Fatal(err)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("idle socket blocked shutdown")
	}
	if err := owner.Close(); err != nil {
		t.Fatal(err)
	}
	for _, p := range []string{dir, file} {
		if _, err := os.Stat(p); !os.IsNotExist(err) {
			t.Fatal("shutdown left discovery or socket files")
		}
	}
}
