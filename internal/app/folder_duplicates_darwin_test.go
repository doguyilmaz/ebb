package app

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/state"
)

func folderSearchFixture(t *testing.T) (*App, string) {
	t.Helper()
	a, _, _ := inspectionApp(t)
	root := filepath.Join(a.Env.Home(), "Documents")
	for _, name := range []string{"A/copy.pdf", "B/copy.pdf"} {
		write(t, filepath.Join(root, name), 2<<20)
	}
	return a, root
}

func readyFolderSearch(t *testing.T, a *App, root, id string) api.FolderDuplicatesState {
	t.Helper()
	initial, err := a.StartFolderDuplicatesContext(context.Background(), api.FolderDuplicatesRequest{ID: id, Path: root}, nil, nil)
	if err != nil || initial.State != "running" {
		t.Fatalf("start: %+v %v", initial, err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	ready, err := a.FolderDuplicates(ctx, id, true)
	if err != nil || ready.State != "ready" || ready.Result == nil || len(ready.Result.Groups) != 1 {
		t.Fatalf("ready: %+v %v", ready, err)
	}
	return ready
}

func TestFolderSearchWithoutDiskScanKeepsPersistedResultsAndOwnsDisplayState(t *testing.T) {
	a, root := folderSearchFixture(t)
	previous := dupes.Result{Root: "/previous", Time: a.Env.Now()}
	if err := state.SaveJSON(a.statePath("duplicates.json"), previous); err != nil {
		t.Fatal(err)
	}
	before, err := os.ReadFile(a.statePath("duplicates.json"))
	if err != nil {
		t.Fatal(err)
	}
	id := strings.Repeat("1", 32)
	ready := readyFolderSearch(t, a, root, id)
	if ready.Result.Verification != dupes.OwnedFolderVerification || ready.Inventory == nil || ready.Inventory.Files != 2 || ready.Discovery == nil || ready.Content == nil {
		t.Fatalf("missing discovery/content evidence: %+v", ready)
	}
	if _, err := a.Last(); !errors.Is(err, ErrNeverScanned) {
		t.Fatalf("invented global scan: %v", err)
	}
	after, err := os.ReadFile(a.statePath("duplicates.json"))
	if err != nil || string(before) != string(after) || a.Duplicates().Result.Root != previous.Root {
		t.Fatal("folder search replaced saved disk-search result", err)
	}
	keep := ready.Result.Groups[0].Copies[0].Path
	ready.Result.Groups[0].Copies[0].Path = "/changed"
	ready.Result.Groups[0].Copies[0].Stamp.Ino = 0
	ready.Discovery.Path = "/changed"
	ready.Inventory.Files = 0
	ready.Content.Phase = "changed"
	fresh, err := a.FolderDuplicates(context.Background(), id, false)
	if err != nil || fresh.Result.Groups[0].Copies[0].Path != keep || fresh.Result.Groups[0].Copies[0].Stamp.Ino == 0 || fresh.Inventory.Files != 2 || fresh.Discovery.Path == "/changed" || fresh.Content.Phase == "changed" {
		t.Fatal("display state aliased the owner", err)
	}
	if _, err := a.StartFolderDuplicatesContext(context.Background(), api.FolderDuplicatesRequest{ID: id, Path: root}, nil, nil); !errors.Is(err, ErrNoFolderSearch) {
		t.Fatalf("reused identity: %v", err)
	}
	retired, err := a.CancelFolderDuplicates(context.Background(), id)
	if err != nil || retired.State != "cancelled" || retired.Result != nil {
		t.Fatalf("retire: %+v %v", retired, err)
	}
	a.mu.Lock()
	entry := a.folderSearches[id]
	retained := entry.result != nil || entry.bytes != 0 || entry.expiry != nil
	a.mu.Unlock()
	if retained {
		t.Fatal("cancel retained content proof or expiry timer")
	}
}

func TestFolderSearchCancelBeforeStartCannotLeaveALateWorker(t *testing.T) {
	a, root := folderSearchFixture(t)
	for i := range 70 {
		id := fmt.Sprintf("%032x", i)
		if _, err := a.CancelFolderDuplicates(context.Background(), id); err != nil {
			t.Fatal(err)
		}
		if _, err := a.StartFolderDuplicatesContext(context.Background(), api.FolderDuplicatesRequest{ID: id, Path: root}, nil, nil); !errors.Is(err, ErrNoFolderSearch) {
			t.Fatalf("late start: %v", err)
		}
	}
	a.mu.Lock()
	retained := len(a.cancelledFolderSearches)
	active := a.workActive || a.activeFolderSearch != ""
	a.mu.Unlock()
	if retained > 64 || active {
		t.Fatalf("tombstones %d, active %t", retained, active)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := a.StartFolderDuplicatesContext(ctx, api.FolderDuplicatesRequest{ID: strings.Repeat("f", 32), Path: root}, nil, nil); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancelled admission: %v", err)
	}
}

func TestFolderSearchCancellationAndShutdownDrainCompletion(t *testing.T) {
	for _, scenario := range []struct {
		shutdown bool
		phase    string
	}{{false, "sample"}, {true, "sample"}, {false, "hash"}, {true, "hash"}} {
		t.Run(fmt.Sprintf("%s/shutdown=%t", scenario.phase, scenario.shutdown), func(t *testing.T) {
			a, root := folderSearchFixture(t)
			id := strings.Repeat("a", 32)
			entered, release, completed, finishCallback := make(chan struct{}), make(chan struct{}), make(chan api.FolderDuplicatesState, 1), make(chan struct{})
			var once sync.Once
			var releaseOnce, callbackOnce sync.Once
			unblock := func() { releaseOnce.Do(func() { close(release) }) }
			unblockCallback := func() { callbackOnce.Do(func() { close(finishCallback) }) }
			defer unblock()
			defer unblockCallback()
			_, err := a.StartFolderDuplicatesContext(context.Background(), api.FolderDuplicatesRequest{ID: id, Path: root}, func(s api.FolderDuplicatesState) {
				if s.Content != nil && s.Content.Phase == scenario.phase && (scenario.phase == "sample" && s.Content.Done == 0 || scenario.phase == "hash" && s.Content.Total > 0 && s.Content.Done == s.Content.Total) {
					once.Do(func() { close(entered); <-release })
				}
			}, func(s api.FolderDuplicatesState) { completed <- s; <-finishCallback })
			if err != nil {
				t.Fatal(err)
			}
			select {
			case <-entered:
			case <-time.After(5 * time.Second):
				t.Fatal("search did not reach content")
			}
			if _, err := a.StartFolderDuplicatesContext(context.Background(), api.FolderDuplicatesRequest{ID: strings.Repeat("b", 32), Path: root}, nil, nil); !errors.Is(err, ErrWorkBusy) {
				t.Fatalf("competing search: %v", err)
			}
			if _, err := a.Scan(context.Background(), ScanOptions{Root: root}, nil); !errors.Is(err, ErrWorkBusy) {
				t.Fatalf("competing scan: %v", err)
			}
			var drained <-chan struct{}
			if scenario.shutdown {
				drained = a.BeginShutdown()
			} else {
				ctx, cancel := context.WithCancel(context.Background())
				cancel() // cancellation registers even when waiting cannot continue
				if _, err := a.CancelFolderDuplicates(ctx, id); !errors.Is(err, context.Canceled) {
					t.Fatalf("cancel wait: %v", err)
				}
			}
			unblock()
			select {
			case final := <-completed:
				if final.State != "cancelled" || final.Result != nil {
					t.Fatalf("late completion published: %+v", final)
				}
			case <-time.After(5 * time.Second):
				t.Fatal("cancelled worker did not finish")
			}
			if scenario.shutdown {
				select {
				case <-drained:
					t.Fatal("shutdown abandoned completion callback")
				default:
				}
			}
			unblockCallback()
			select {
			case <-a.BeginShutdown():
			case <-time.After(5 * time.Second):
				t.Fatal("shutdown did not drain")
			}
		})
	}
}

func TestFolderSearchCacheRetirementAndFreshResultLifetime(t *testing.T) {
	a, root := folderSearchFixture(t)
	for n := range 5 {
		ready := readyFolderSearch(t, a, root, fmt.Sprintf("%032x", n))
		if ready.Expires.Sub(a.Env.Now()) != folderSearchLifetime {
			t.Fatal("result lifetime consumed by discovery")
		}
	}
	a.mu.Lock()
	count := 0
	var live *folderSearchEntry
	for _, entry := range a.folderSearches {
		if entry.result != nil {
			count++
			live = entry
		} else if entry.expiry != nil || entry.bytes != 0 {
			t.Error("evicted result retained resources")
		}
	}
	if count != 3 {
		t.Errorf("retained %d results", count)
	}
	// Exercise the real deadline callback without a 15-minute fixture wait.
	live.expiry.Reset(time.Millisecond)
	a.mu.Unlock()
	deadline := time.After(5 * time.Second)
	tick := time.NewTicker(time.Millisecond)
	defer tick.Stop()
	for {
		a.mu.Lock()
		expired := live.result == nil && live.bytes == 0 && live.expiry == nil && live.state.State == "expired"
		a.mu.Unlock()
		if expired {
			break
		}
		select {
		case <-tick.C:
		case <-deadline:
			t.Fatal("timer retained content proof")
		}
	}
	<-a.BeginShutdown()
	a.mu.Lock()
	defer a.mu.Unlock()
	for _, entry := range a.folderSearches {
		if entry.result != nil || entry.expiry != nil || entry.bytes != 0 {
			t.Fatal("shutdown retained content proof")
		}
	}
}
