package app

import (
	"context"
	"errors"
	"path/filepath"
	"sync"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/fsevents"
	"github.com/doguyilmaz/ebb/internal/tree"
)

func TestShutdownIsIdempotentAndClosesOperationAdmission(t *testing.T) {
	a := &App{}
	done := a.BeginShutdown()
	if repeated := a.BeginShutdown(); repeated != done {
		t.Fatal("shutdown must share a single completion")
	}
	<-done
	opt := ScanOptions{Root: "/fixture"}
	_, scan := a.Scan(context.Background(), opt, nil)
	startScan := a.StartScan(opt, nil, nil)
	_, search := a.FindDuplicates(context.Background(), "/fixture", 0, nil)
	startSearch := a.StartDuplicates("/fixture", 0, nil, nil)
	_, execute := a.Execute(context.Background(), "unknown", nil)
	undo := a.Undo("unknown")
	for _, err := range []error{scan, startScan, search, startSearch, execute, undo} {
		if !errors.Is(err, ErrShuttingDown) {
			t.Errorf("operation admitted after shutdown: %v", err)
		}
	}
	// A late watcher must not perform I/O on an already-closing app.
	a.Watch(context.Background())
}

func TestShutdownWaitsForBackgroundCompletionCallback(t *testing.T) {
	a, root := testApp(t)
	entered, release := make(chan struct{}), make(chan struct{})
	var once sync.Once
	unblock := func() { once.Do(func() { close(release) }) }
	defer unblock()
	if err := a.StartScan(ScanOptions{Root: root, Full: true}, nil, func(_ *ScanResult, _ error) {
		close(entered)
		<-release
	}); err != nil {
		t.Fatal(err)
	}
	select {
	case <-entered:
	case <-time.After(5 * time.Second):
		t.Fatal("scan completion callback did not begin")
	}
	done := a.BeginShutdown()
	select {
	case <-done:
		t.Fatal("shutdown returned before the completion callback")
	case <-time.After(50 * time.Millisecond):
	}
	unblock()
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("shutdown did not finish after the callback")
	}
}

func TestShutdownWaitsForReplacedChangeStream(t *testing.T) {
	a, root := testApp(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	started, retiring, release := make(chan struct{}), make(chan struct{}), make(chan struct{})
	var once sync.Once
	unblock := func() { once.Do(func() { close(release) }) }
	old := startWatcher(ctx, root, 0, newChanges(nil, ""), &a.watchers,
		func(ctx context.Context, _ string, _ uint64, _ time.Duration, _ func([]fsevents.Event), _ <-chan fsevents.FlushRequest) error {
			close(started)
			<-ctx.Done()
			close(retiring)
			<-release
			return nil
		})
	defer func() { old.stop(); unblock(); <-old.ended }()
	select {
	case <-started:
	case <-time.After(5 * time.Second):
		t.Fatal("old stream did not start")
	}
	a.watchCtx, a.stopWatching = ctx, cancel
	a.watch = old
	previous := &ScanResult{Tree: tree.New(root)}
	a.cur = &ScanResult{Tree: tree.New(filepath.Join(root, "docs"))}
	a.rewatch(a.cur)
	current := a.watch
	if current == nil || current == old {
		t.Fatal("full-scan replacement did not publish a new stream")
	}
	defer func() { current.stop(); <-current.ended }()
	a.rewatch(previous)
	if a.watch != current {
		t.Fatal("an older scan replaced the current stream")
	}
	select {
	case <-retiring:
	case <-time.After(5 * time.Second):
		t.Fatal("replacement did not cancel the old stream")
	}
	done := a.BeginShutdown()
	select {
	case <-done:
		t.Fatal("shutdown completed while the replaced stream was still cleaning up")
	case <-time.After(50 * time.Millisecond):
	}
	unblock()
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("shutdown did not finish after both streams stopped")
	}
	for _, stream := range []*watcher{old, current} {
		select {
		case <-stream.ended:
		default:
			t.Fatal("shutdown left a change stream running")
		}
	}
}

func TestShutdownDrainsTheWatcherBaselineRead(t *testing.T) {
	a, root := testApp(t)
	if _, err := a.Scan(context.Background(), ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	fresh, err := New(a.Env)
	if err != nil {
		t.Fatal(err)
	}
	_, reading, release := holdReads(t)
	var once sync.Once
	unblock := func() { once.Do(func() { close(release) }) }
	ctx, cancel := context.WithCancel(context.Background())
	watched := make(chan struct{})
	go func() { defer close(watched); fresh.Watch(ctx) }()
	defer func() { cancel(); unblock(); <-watched; <-fresh.BeginShutdown() }()
	select {
	case <-reading:
	case <-time.After(5 * time.Second):
		t.Fatal("watch did not start loading the saved baseline")
	}
	done := fresh.BeginShutdown()
	select {
	case <-watched:
	case <-time.After(5 * time.Second):
		t.Fatal("shutdown did not cancel the monitor's wait for the baseline")
	}
	select {
	case <-done:
		t.Fatal("shutdown released the state directory before the baseline read finished")
	default:
	}
	unblock()
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("shutdown did not finish after the baseline read returned")
	}
	if fresh.watch != nil {
		t.Fatal("the late baseline restarted monitoring")
	}
}

func TestFirstChangeStreamUsesTheCurrentScanWhenStartupReadIsSuperseded(t *testing.T) {
	a, root := testApp(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer func() { cancel(); <-a.BeginShutdown() }()
	a.watchCtx, a.stopWatching = ctx, cancel
	previous := &ScanResult{Tree: tree.New(root)}
	a.cur = &ScanResult{Tree: tree.New(filepath.Join(root, "docs"))}
	a.rewatch(previous)
	if a.watch == nil || a.watch.root != a.cur.Tree.RootPath() {
		t.Fatal("monitor startup did not follow the current scan")
	}
}

func TestShutdownCancelsBackgroundSearchRegisteredAfterTheGateCloses(t *testing.T) {
	a, root := testApp(t)
	if _, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil); err != nil {
		t.Fatal(err)
	}
	fresh, err := New(a.Env)
	if err != nil {
		t.Fatal(err)
	}
	_, reading, release := holdReads(t)
	started, result := make(chan error, 1), make(chan error, 1)
	go func() {
		started <- fresh.StartDuplicates(root, 0, nil, func(_ *dupes.Result, err error) { result <- err })
	}()
	<-reading // Admitted, but still resolving the tree before setting its cancel function.
	done := fresh.BeginShutdown()
	close(release)
	if err := <-started; err != nil {
		t.Fatal(err)
	}
	if err := <-result; !errors.Is(err, context.Canceled) {
		t.Fatalf("late-registered background context was not canceled: %v", err)
	}
	<-done
	if fresh.DuplicateActivity().Running {
		t.Fatal("duplicate search retained its running state")
	}
}

func TestFailedOperationsDoNotStrandShutdown(t *testing.T) {
	for _, kind := range []string{"scan", "start-scan", "search", "start-search", "execute", "undo"} {
		t.Run(kind, func(t *testing.T) {
			a, root := testApp(t)
			path := filepath.Join(root, "missing")
			var err error
			switch kind {
			case "scan":
				_, err = a.Scan(context.Background(), ScanOptions{Root: path}, nil)
			case "start-scan":
				finished := make(chan error, 1)
				if err := a.StartScan(ScanOptions{Root: path}, nil, func(_ *ScanResult, err error) { finished <- err }); err != nil {
					t.Fatal(err)
				}
				err = <-finished
			case "search":
				_, err = a.FindDuplicates(context.Background(), path, 0, nil)
			case "start-search":
				err = a.StartDuplicates(path, 0, nil, nil)
			case "execute":
				_, err = a.Execute(context.Background(), "missing", nil)
			case "undo":
				err = a.Undo("missing")
			}
			if err == nil {
				t.Fatal("fixture did not exercise a failed operation")
			}
			select {
			case <-a.BeginShutdown():
			case <-time.After(5 * time.Second):
				t.Fatal("failed operation retained a shutdown registration")
			}
		})
	}
}
