package fsevents

import (
	"context"
	"os"
	"path/filepath"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

// A saved event cursor can fall inside a coalesced history chunk. Replaying
// the overlapping chunk must retain the changed path at the cursor, not just
// paths whose IDs happen to be greater than it.
func TestReplayIncludesTheHistoryChunkAtTheSavedCursor(t *testing.T) {
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	since := Current()
	folder := filepath.Join(root, "changed")
	if err := os.Mkdir(folder, 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(folder, "file"), []byte("history boundary"), 0600); err != nil {
		t.Fatal(err)
	}
	read := func(cursor uint64) []Event {
		t.Helper()
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		flush := make(chan FlushRequest)
		ended := make(chan error, 1)
		ready := make(chan struct{})
		var once sync.Once
		var mu sync.Mutex
		var events []Event
		go func() {
			ended <- WatchWithFence(ctx, root, cursor, 100*time.Millisecond, func(batch []Event) {
				mu.Lock()
				defer mu.Unlock()
				events = append(events, batch...)
				for _, event := range batch {
					if event.Flags&HistoryDone != 0 {
						once.Do(func() { close(ready) })
					}
				}
			}, flush, t.TempDir())
		}()
		defer func() {
			cancel()
			if err := <-ended; err != nil {
				t.Error(err)
			}
		}()
		select {
		case <-ready:
		case <-ctx.Done():
			t.Fatal("history did not finish")
		}
		done := make(chan bool, 1)
		select {
		case flush <- FlushRequest{Context: ctx, Done: done}:
		case <-ctx.Done():
			t.Fatal("flush not accepted")
		}
		select {
		case confirmed := <-done:
			if !confirmed {
				t.Fatal("delivery not confirmed")
			}
		case <-ctx.Done():
			t.Fatal("delivery timed out")
		}
		mu.Lock()
		defer mu.Unlock()
		return append([]Event(nil), events...)
	}
	initial := read(since)
	var cursor uint64
	for _, event := range initial {
		if event.Path == folder && event.Flags&HistoryDone == 0 {
			cursor = max(cursor, event.ID)
		}
	}
	if cursor == 0 {
		t.Fatalf("initial change missing: %+v", initial)
	}
	replayed := read(cursor)
	for _, event := range replayed {
		if event.Path == folder && event.ID <= cursor && event.Flags&HistoryDone == 0 {
			return
		}
	}
	t.Fatalf("saved cursor %d skipped the changed path in its history chunk: %+v", cursor, replayed)
}

func TestInitialCatchUpKeepsLiveDeliveryAndDoesNotReplayEveryFlush(t *testing.T) {
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	parent := t.TempDir()
	since := Current()
	before, after := filepath.Join(root, "before"), filepath.Join(root, "after")
	if err := os.Mkdir(before, 0700); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	flush := make(chan FlushRequest)
	ended := make(chan error, 1)
	var active atomic.Int32
	var histories atomic.Int32
	var mu sync.Mutex
	seen := map[string]bool{}
	go func() {
		ended <- WatchWithFence(ctx, root, since, 100*time.Millisecond, func(events []Event) {
			if active.Add(1) != 1 {
				t.Error("overlapping streams called the consumer concurrently")
			}
			defer active.Add(-1)
			mu.Lock()
			defer mu.Unlock()
			for _, event := range events {
				if event.Flags&HistoryDone != 0 {
					histories.Add(1)
				} else {
					seen[event.Path] = true
				}
			}
		}, flush, parent)
	}()
	defer func() {
		cancel()
		if err := <-ended; err != nil {
			t.Error(err)
		}
		entries, err := os.ReadDir(parent)
		if err != nil || len(entries) != 0 {
			t.Errorf("catch-up left private markers: %v %v", entries, err)
		}
	}()
	for attempt := range 3 {
		if attempt == 1 {
			if err := os.Mkdir(after, 0700); err != nil {
				t.Fatal(err)
			}
		}
		done := make(chan bool, 1)
		select {
		case flush <- FlushRequest{Context: ctx, Done: done}:
		case <-ctx.Done():
			t.Fatal("flush not accepted")
		}
		select {
		case confirmed := <-done:
			if !confirmed {
				t.Fatal("delivery not confirmed")
			}
		case <-ctx.Done():
			t.Fatal("delivery timed out")
		}
		if got := histories.Load(); got != 2 {
			t.Fatalf("flush %d: history callbacks=%d, want initial + one catch-up", attempt, got)
		}
		mu.Lock()
		found := seen[before] && (attempt == 0 || seen[after])
		mu.Unlock()
		if !found {
			t.Fatalf("flush %d lost pre-start or subsequent live changes", attempt)
		}
	}
}

func TestCancellationDuringCatchUpDrainsBothNativeStreams(t *testing.T) {
	root, parent := t.TempDir(), t.TempDir()
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	flush := make(chan FlushRequest)
	ended := make(chan error, 1)
	catchingUp, release := make(chan struct{}), make(chan struct{})
	var releaseOnce sync.Once
	unblock := func() { releaseOnce.Do(func() { close(release) }) }
	defer unblock()
	var histories atomic.Int32
	go func() {
		ended <- WatchWithFence(ctx, root, Current(), 100*time.Millisecond, func(events []Event) {
			for _, event := range events {
				if event.Flags&HistoryDone != 0 && histories.Add(1) == 2 {
					close(catchingUp)
					<-release
				}
			}
		}, flush, parent)
	}()
	done := make(chan bool, 1)
	select {
	case flush <- FlushRequest{Context: ctx, Done: done}:
	case <-ctx.Done():
		unblock()
		<-ended
		t.Fatal("flush not accepted")
	}
	select {
	case <-catchingUp:
	case <-ctx.Done():
		unblock()
		<-ended
		t.Fatal("catch-up did not start")
	}
	cancel()
	unblock()
	select {
	case err := <-ended:
		if err != nil {
			t.Fatal(err)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("native streams did not finish after cancellation")
	}
	select {
	case confirmed := <-done:
		if confirmed {
			t.Fatal("cancelled catch-up authorized an incremental update")
		}
	default:
	}
	entries, err := os.ReadDir(parent)
	if err != nil || len(entries) != 0 {
		t.Fatalf("cancelled catch-up left markers: %v %v", entries, err)
	}
}
