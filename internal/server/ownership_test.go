package server

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"sync"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestOnlyOneServerOwnsAStateDirectoryAcrossDifferentPorts(t *testing.T) {
	c := newClient(t)
	ctx, cancel := context.WithCancel(context.Background())
	ready, stopped := make(chan struct{}), make(chan error, 1)
	go func() { stopped <- Serve(ctx, c.s, "127.0.0.1:0", func(string) { close(ready) }) }()
	<-ready
	t.Cleanup(func() { cancel(); <-stopped })
	other, err := app.New(c.app.Env)
	if err != nil {
		t.Fatal(err)
	}
	secondContext, stopSecond := context.WithTimeout(context.Background(), 100*time.Millisecond)
	defer stopSecond()
	accepted := false
	err = Serve(secondContext, New(other, "other", "fixture"), "127.0.0.1:0", func(string) { accepted = true })
	if err == nil || accepted {
		t.Fatal("a second server acquired the same state on another port")
	}
}

func TestEngineOwnershipIncludesDrainingCompletionCallbacks(t *testing.T) {
	c := newClient(t)
	entered, release := make(chan struct{}), make(chan struct{})
	var once sync.Once
	resume := func() { once.Do(func() { close(release) }) }
	defer resume()
	if err := c.app.StartScan(app.ScanOptions{Root: c.app.Env.Home(), Full: true}, nil, func(_ *app.ScanResult, _ error) { close(entered); <-release }); err != nil {
		t.Fatal(err)
	}
	<-entered
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	ready, stopped := make(chan struct{}), make(chan error, 1)
	go func() { stopped <- Serve(ctx, c.s, "127.0.0.1:0", func(string) { close(ready) }) }()
	<-ready
	cancel()
	select {
	case err := <-stopped:
		t.Fatalf("server returned before callback: %v", err)
	case <-time.After(30 * time.Millisecond):
	}
	path := filepath.Join(sys.StateDir(c.app.Env), "engine.lock")
	lease, err := state.TryLease(path)
	if lease != nil {
		lease.Close()
	}
	if !errors.Is(err, state.ErrLeaseBusy) {
		t.Errorf("draining server released ownership: %v", err)
	}
	resume()
	if err := <-stopped; err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(statusPath(c.app.Env)); !os.IsNotExist(err) {
		t.Fatal("finished server retained discovery")
	}
	if owner, err := OpenEngine(c.app.Env); err != nil {
		t.Fatalf("finished owner blocked replacement: %v", err)
	} else {
		owner.Close()
	}
}

func TestOwnerCloseKeepsAnotherInstanceDiscovery(t *testing.T) {
	c := newClient(t)
	owner, err := OpenEngine(c.app.Env)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { owner.Close() })
	foreign := Status{PID: os.Getpid(), Port: 47349, Instance: "foreign-instance"}
	if err := WriteStatus(c.app.Env, foreign); err != nil {
		t.Fatal(err)
	}
	if err := owner.Close(); err != nil {
		t.Fatal(err)
	}
	var saved Status
	if err := state.LoadJSON(statusPath(c.app.Env), &saved); err != nil || saved != foreign {
		t.Fatalf("owner deleted a foreign record: %v", err)
	}
}

func TestDiscoveryWriteFailureDoesNotAdvertiseAndReleasesOwnership(t *testing.T) {
	c := newClient(t)
	path := statusPath(c.app.Env)
	if err := os.MkdirAll(path, 0o700); err != nil {
		t.Fatal(err)
	}
	owner, err := OpenEngine(c.app.Env)
	if err != nil {
		t.Fatal(err)
	}
	ready := false
	err = owner.Serve(context.Background(), c.s, "127.0.0.1:0", false, func(string) { ready = true })
	owner.Close()
	if err == nil || ready {
		t.Fatal("engine advertised despite failing to publish discovery")
	}
	if err := os.Remove(path); err != nil {
		t.Fatal(err)
	}
	if next, err := OpenEngine(c.app.Env); err != nil {
		t.Fatalf("failed startup retained ownership: %v", err)
	} else {
		next.Close()
	}
}

func TestEngineReservationPreventsBootstrapFromChangingItsToken(t *testing.T) {
	c := newClient(t)
	owner, err := OpenEngine(c.app.Env)
	if err != nil {
		t.Fatal(err)
	}
	defer owner.Close()
	if other, err := OpenEngine(c.app.Env); !errors.Is(err, ErrEngineOwned) {
		if other != nil {
			other.Close()
		}
		t.Fatalf("another engine entered bootstrap: %v", err)
	}
	if token, err := LoadOrCreateToken(c.app.Env); err != nil || token != owner.Token() {
		t.Fatal("client bootstrap changed the owning engine token")
	}
}

func TestClientCannotRotateAMissingTokenUnderAnOwningEngine(t *testing.T) {
	c := newClient(t)
	owner, err := OpenEngine(c.app.Env)
	if err != nil {
		t.Fatal(err)
	}
	defer owner.Close()
	if err := os.Remove(filepath.Join(sys.StateDir(c.app.Env), "ui-token")); err != nil {
		t.Fatal(err)
	}
	if _, err := LoadOrCreateToken(c.app.Env); !errors.Is(err, ErrEngineOwned) {
		t.Fatalf("client replaced a running engine's missing token: %v", err)
	}
	if savedToken(c.app.Env) != "" {
		t.Fatal("client created a different token under a live owner")
	}
}

func TestEngineCanReplaceDeadDiscoveryAndKeepTheExistingToken(t *testing.T) {
	c := newClient(t)
	token, err := LoadOrCreateToken(c.app.Env)
	if err != nil {
		t.Fatal(err)
	}
	if err := WriteStatus(c.app.Env, Status{PID: 999999, Port: 47349, Instance: "dead-instance"}); err != nil {
		t.Fatal(err)
	}
	owner, err := OpenEngine(c.app.Env)
	if err != nil {
		t.Fatal(err)
	}
	defer owner.Close()
	if owner.Token() != token {
		t.Fatal("replacement rotated the existing token")
	}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	err = owner.Serve(ctx, c.s, "127.0.0.1:0", false, func(string) {
		var current Status
		if err := state.LoadJSON(statusPath(c.app.Env), &current); err != nil || current.Instance != owner.instance || current.PID != os.Getpid() || current.Port == 0 {
			t.Errorf("dead discovery was not replaced by the current owner: %v", err)
		}
		cancel()
	})
	if err != nil {
		t.Fatal(err)
	}
}

func TestConcurrentTokenBootstrapReturnsOneStableToken(t *testing.T) {
	home := t.TempDir()
	env := &sys.Fake{HomeDir: home, GOOS: "darwin", Envs: map[string]string{sys.HomeEnv: home}}
	const count = 32
	start := make(chan struct{})
	var group sync.WaitGroup
	tokens := make(chan string, count)
	errors := make(chan error, count)
	for range count {
		group.Add(1)
		go func() {
			defer group.Done()
			<-start
			token, err := LoadOrCreateToken(env)
			if err != nil {
				errors <- err
				return
			}
			tokens <- token
		}()
	}
	close(start)
	group.Wait()
	close(tokens)
	close(errors)
	for err := range errors {
		t.Errorf("bootstrap: %v", err)
	}
	unique := map[string]bool{}
	for token := range tokens {
		unique[token] = true
	}
	if len(unique) != 1 {
		t.Fatalf("competing callers received %d different API tokens", len(unique))
	}
	saved, err := LoadOrCreateToken(env)
	if err != nil || !unique[saved] {
		t.Fatal("persisted token differs from callers' token")
	}
}
