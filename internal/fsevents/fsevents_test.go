//go:build darwin

package fsevents

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"
)

func TestWatchReplaysHistory(t *testing.T) {
	dir, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	since := Current()
	if since == 0 || UUID(dir) == "" {
		t.Fatalf("current %d, uuid %q", since, UUID(dir))
	}
	if err := os.MkdirAll(filepath.Join(dir, "sub"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "sub", "f"), []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}
	time.Sleep(1500 * time.Millisecond)

	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	var mu sync.Mutex
	var sawSub, done bool
	ended := make(chan error, 1)
	go func() {
		ended <- Watch(ctx, dir, since, 100*time.Millisecond, func(evs []Event) {
			mu.Lock()
			defer mu.Unlock()
			for _, e := range evs {
				if e.Flags&HistoryDone != 0 {
					done = true
				}
				if strings.HasSuffix(e.Path, "/sub") && !strings.HasSuffix(e.Path, "/") {
					sawSub = true
				}
			}
			if done && sawSub {
				cancel()
			}
		}, nil)
	}()
	<-ctx.Done()
	if err := <-ended; err != nil {
		t.Fatal(err)
	}
	mu.Lock()
	defer mu.Unlock()
	if !done || !sawSub {
		t.Fatalf("history done %v, saw the new folder %v", done, sawSub)
	}
}

// A long stream latency must never turn an unobserved marker into success.
// Ordinary positive delivery is covered with the app's 100 ms latency in the
// fence lifecycle and immediate-rescan regressions.
func TestFlushConfirmsObservedChangesOrReturnsAtItsDeadline(t *testing.T) {
	dir, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	ended := make(chan error, 1)
	defer func() {
		cancel()
		if err := <-ended; err != nil {
			t.Error(err)
		}
	}()
	var mu sync.Mutex
	sub := filepath.Join(dir, "a")
	saw := false
	seen := func() bool { mu.Lock(); defer mu.Unlock(); return saw }
	flush := make(chan FlushRequest)
	go func() {
		ended <- Watch(ctx, dir, Current(), 10*time.Second, func(evs []Event) {
			mu.Lock()
			defer mu.Unlock()
			for _, e := range evs {
				saw = saw || e.Path == sub
			}
		}, flush)
	}()
	if err := os.Mkdir(sub, 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(sub, "f"), nil, 0600); err != nil {
		t.Fatal(err)
	}
	requestCtx, stop := context.WithTimeout(ctx, 300*time.Millisecond)
	defer stop()
	done := make(chan bool, 1)
	select {
	case flush <- FlushRequest{Context: requestCtx, Done: done}:
	case <-requestCtx.Done():
		t.Fatal("flush request was not accepted")
	}
	select {
	case verified := <-done:
		if verified && !seen() {
			t.Fatal("flush reported success before the preceding file event reached its consumer")
		}
	case <-requestCtx.Done():
		// A deadline is an unconfirmed request, so the app fully scans instead.
	}
}
