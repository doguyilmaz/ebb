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

func TestFenceConfirmsReadonlyRootWithoutWritingIntoItAndCleansUp(t *testing.T) {
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	parent := t.TempDir()
	if err := os.Chmod(root, 0500); err != nil {
		t.Fatal(err)
	}
	defer os.Chmod(root, 0700)
	before, err := os.Stat(root)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	flush := make(chan FlushRequest)
	ended := make(chan error, 1)
	var mu sync.Mutex
	var exposed []Event
	go func() {
		ended <- WatchWithFence(ctx, root, Current(), 100*time.Millisecond, func(events []Event) {
			mu.Lock()
			defer mu.Unlock()
			for _, event := range events {
				if strings.Contains(event.Path, "ebb-fsevents-") && event.Flags&HistoryDone == 0 && !Lost(event.Flags) {
					exposed = append(exposed, event)
				}
			}
		}, flush, parent)
	}()
	defer func() {
		cancel()
		if err := <-ended; err != nil {
			t.Error(err)
		}
	}()
	for range 3 {
		requestCtx, stop := context.WithTimeout(ctx, 3*time.Second)
		done := make(chan bool, 1)
		select {
		case flush <- FlushRequest{Context: requestCtx, Done: done}:
		case <-requestCtx.Done():
			stop()
			t.Fatal("flush was not accepted")
		}
		select {
		case verified := <-done:
			if !verified {
				stop()
				t.Fatal("delivery boundary was not confirmed")
			}
		case <-requestCtx.Done():
			stop()
			t.Fatal("delivery boundary timed out")
		}
		stop()
	}
	after, err := os.Stat(root)
	if err != nil {
		t.Fatal(err)
	}
	if !before.ModTime().Equal(after.ModTime()) {
		t.Fatal("flushing wrote into the selected read-only folder")
	}
	entries, err := os.ReadDir(root)
	if err != nil || len(entries) != 0 {
		t.Fatalf("selected root changed: %v %v", entries, err)
	}
	mu.Lock()
	defer mu.Unlock()
	if len(exposed) != 0 {
		t.Fatalf("private markers reached the scan consumer: %+v", exposed)
	}
}

func TestCancelledFenceDoesNotPreventTheNextFlushOrLeaveMarkers(t *testing.T) {
	root, parent := t.TempDir(), t.TempDir()
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	flush := make(chan FlushRequest)
	ended := make(chan error, 1)
	go func() {
		ended <- WatchWithFence(ctx, root, Current(), 100*time.Millisecond, func([]Event) {}, flush, parent)
	}()
	defer cancel()
	cancelled, stop := context.WithCancel(ctx)
	stop()
	select {
	case flush <- FlushRequest{Context: cancelled, Done: make(chan bool, 1)}:
	case <-ctx.Done():
		t.Fatal("cancelled flush was not accepted")
	}
	requestCtx, stop := context.WithTimeout(ctx, 3*time.Second)
	defer stop()
	done := make(chan bool, 1)
	select {
	case flush <- FlushRequest{Context: requestCtx, Done: done}:
	case <-requestCtx.Done():
		t.Fatal("next flush was blocked")
	}
	select {
	case verified := <-done:
		if !verified {
			t.Fatal("next flush could not confirm delivery")
		}
	case <-requestCtx.Done():
		t.Fatal("next flush timed out")
	}
	cancel()
	select {
	case err := <-ended:
		if err != nil {
			t.Fatal(err)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("watcher did not stop")
	}
	entries, err := os.ReadDir(parent)
	if err != nil || len(entries) != 0 {
		t.Fatalf("private delivery directories survived normal stop: %v %v", entries, err)
	}
}
