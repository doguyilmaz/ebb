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

func imageCatalogFixture(t *testing.T) (*App, string) {
	t.Helper()
	a, _, _ := inspectionApp(t)
	root := filepath.Join(a.Env.Home(), "Documents")
	for _, name := range []string{"A/copy.png", "B/copy.png"} {
		write(t, filepath.Join(root, name), 2<<20)
	}
	return a, root
}

func readyImageCatalog(t *testing.T, a *App, root, id string) api.ImageCatalogState {
	t.Helper()
	initial, err := a.StartImageCatalogContext(context.Background(), api.ImageCatalogRequest{ID: id, Path: root}, nil, nil)
	if err != nil || initial.State != "running" {
		t.Fatalf("start: %+v %v", initial, err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	ready, err := a.ImageCatalog(ctx, id, true)
	if err != nil || ready.State != "ready" || ready.Summary == nil || ready.Summary.Candidates != 2 {
		t.Fatalf("ready: %+v %v", ready, err)
	}
	return ready
}

func TestImageCatalogPagesChecksAndImmutableDisplayKeepDiskStateSeparate(t *testing.T) {
	a, root := imageCatalogFixture(t)
	previous := dupes.Result{Root: "/previous", Time: a.Env.Now()}
	if err := state.SaveJSON(a.statePath("duplicates.json"), previous); err != nil {
		t.Fatal(err)
	}
	before, err := os.ReadFile(a.statePath("duplicates.json"))
	if err != nil {
		t.Fatal(err)
	}
	id := strings.Repeat("1", 32)
	ready := readyImageCatalog(t, a, root, id)
	if ready.Discovery == nil || ready.Discovery.Phase != "checking-images" {
		t.Fatal("missing metadata progress")
	}
	page, err := a.ImageCatalogPage(context.Background(), id, 0, 1)
	if err != nil || len(page.Page.Candidates) != 1 || page.Page.Summary.Candidates != 2 {
		t.Fatalf("first page: %+v %v", page, err)
	}
	selected := page.Page.Candidates[0].Path
	second, err := a.ImageCatalogPage(context.Background(), id, 1, 1)
	if err != nil || len(second.Page.Candidates) != 1 || second.Page.Candidates[0].Path == selected {
		t.Fatal("pagination repeated or omitted entry", err)
	}
	terminal, err := a.ImageCatalogPage(context.Background(), id, 2, 1)
	if err != nil || len(terminal.Page.Candidates) != 0 {
		t.Fatal("end page", err)
	}
	page.Page.Candidates[0].Stamp.Ino = 0
	ready.Summary.Candidates = 0
	ready.Discovery.Path = "/changed"
	checked, err := a.CheckImageCatalog(context.Background(), id, []string{selected})
	if err != nil || len(checked.Candidates) != 1 || checked.Candidates[0].Stamp.Ino == 0 || checked.Root != root {
		t.Fatalf("check: %+v %v", checked, err)
	}
	fresh, err := a.ImageCatalog(context.Background(), id, false)
	if err != nil || fresh.Summary.Candidates != 2 || fresh.Discovery.Path == "/changed" {
		t.Fatal("display aliases owner", err)
	}
	for _, paths := range [][]string{nil, {selected, selected}, make([]string, 514)} {
		if _, err := a.CheckImageCatalog(context.Background(), id, paths); !errors.Is(err, ErrImageCatalogBatch) {
			t.Fatal("invalid batch admitted", err)
		}
	}
	for _, paths := range [][]string{{filepath.Join(root, "foreign.png")}, {"/foreign.png"}} {
		if _, err := a.CheckImageCatalog(context.Background(), id, paths); !errors.Is(err, ErrImageCatalogChanged) {
			t.Fatal("unowned candidate admitted", err)
		}
	}
	for _, args := range [][2]int{{-1, 1}, {0, 257}, {3, 1}} {
		if _, err := a.ImageCatalogPage(context.Background(), id, args[0], args[1]); !errors.Is(err, ErrImageCatalogPage) {
			t.Fatal("invalid page admitted", err)
		}
	}
	if _, err := a.Last(); !errors.Is(err, ErrNeverScanned) {
		t.Fatal("invented global scan", err)
	}
	after, err := os.ReadFile(a.statePath("duplicates.json"))
	if err != nil || string(before) != string(after) {
		t.Fatal("changed saved duplicate result", err)
	}
	if _, err := a.FolderDuplicates(context.Background(), id, false); !errors.Is(err, ErrNoFolderSearch) {
		t.Fatal("visual owner became exact-copy owner", err)
	}
	if err := os.WriteFile(selected, []byte("changed"), 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := a.CheckImageCatalog(context.Background(), id, []string{selected}); !errors.Is(err, ErrImageCatalogChanged) {
		t.Fatal("changed file retained a valid check", err)
	}
	cancelled, err := a.CancelImageCatalog(context.Background(), id)
	if err != nil || cancelled.State != "cancelled" || cancelled.Summary != nil {
		t.Fatal("cancellation retained catalog", err)
	}
	if _, err := a.ImageCatalogPage(context.Background(), id, 0, 1); !errors.Is(err, ErrNoImageCatalog) {
		t.Fatal("cancelled pages still readable", err)
	}
}

func TestPDFCatalogAdmitsOnlyPDFsAndKeepsExactResultsSeparate(t *testing.T) {
	a, root := imageCatalogFixture(t)
	ctx := context.Background()
	pdf := filepath.Join(root, "A/reference.PDF")
	write(t, pdf, 1234)
	id := strings.Repeat("9", 32)
	if _, err := a.StartImageCatalogContext(ctx, api.ImageCatalogRequest{ID: id, Path: root, Kind: "video"}, nil, nil); !errors.Is(err, ErrImageCatalogRequest) {
		t.Fatalf("unknown visual kind admitted: %v", err)
	}
	if _, err := a.StartImageCatalogContext(ctx, api.ImageCatalogRequest{ID: id, Path: root, Kind: "pdf"}, nil, nil); err != nil {
		t.Fatal(err)
	}
	ready, err := a.ImageCatalog(ctx, id, true)
	if err != nil || ready.State != "ready" || ready.Kind != "pdf" || ready.Summary == nil || ready.Summary.Candidates != 1 {
		t.Fatalf("PDF inventory: %+v %v", ready, err)
	}
	page, err := a.ImageCatalogPage(ctx, id, 0, 256)
	if err != nil || len(page.Page.Candidates) != 1 || page.Page.Candidates[0].Path != pdf || page.Page.Candidates[0].LogicalBytes != 1234 {
		t.Fatalf("PDF candidate: %+v %v", page, err)
	}
	if _, err := a.CheckImageCatalog(ctx, id, []string{filepath.Join(root, "A/copy.png")}); !errors.Is(err, ErrImageCatalogChanged) {
		t.Fatalf("photo admitted to PDF file check: %v", err)
	}
	if checked, err := a.CheckImageCatalog(ctx, id, []string{pdf}); err != nil || len(checked.Candidates) != 1 || checked.Candidates[0].Stamp.Ino == 0 {
		t.Fatalf("PDF lost its private file proof: %+v %v", checked, err)
	}
	if _, err := a.FolderDuplicates(ctx, id, false); !errors.Is(err, ErrNoFolderSearch) {
		t.Fatalf("PDF comparison became an exact-copy owner: %v", err)
	}
	if err := os.WriteFile(pdf, []byte("changed"), 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := a.CheckImageCatalog(ctx, id, []string{pdf}); !errors.Is(err, ErrImageCatalogChanged) {
		t.Fatalf("changed PDF kept its proof: %v", err)
	}
}

func TestImageCatalogCancelBeforeStartCannotLeaveALateWorker(t *testing.T) {
	a, root := imageCatalogFixture(t)
	for i := range 70 {
		id := fmt.Sprintf("%032x", i)
		if _, err := a.CancelImageCatalog(context.Background(), id); err != nil {
			t.Fatal(err)
		}
		if _, err := a.StartImageCatalogContext(context.Background(), api.ImageCatalogRequest{ID: id, Path: root}, nil, nil); !errors.Is(err, ErrNoImageCatalog) {
			t.Fatalf("late start: %v", err)
		}
	}
	a.mu.Lock()
	retained := len(a.cancelledImageCatalogs)
	active := a.workActive || a.activeImageCatalog != ""
	a.mu.Unlock()
	if retained > 64 || active {
		t.Fatalf("tombstones %d, active %t", retained, active)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := a.StartImageCatalogContext(ctx, api.ImageCatalogRequest{ID: strings.Repeat("f", 32), Path: root}, nil, nil); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancelled admission: %v", err)
	}
}

func TestImageCatalogCancellationAndShutdownDrainCompletion(t *testing.T) {
	for _, scenario := range []struct {
		shutdown bool
		phase    string
	}{{false, "discovering"}, {true, "discovering"}, {false, "checking-images"}, {true, "checking-images"}} {
		t.Run(fmt.Sprintf("%s/shutdown=%t", scenario.phase, scenario.shutdown), func(t *testing.T) {
			a, root := imageCatalogFixture(t)
			id := strings.Repeat("a", 32)
			entered, release, completed, finishCallback := make(chan struct{}), make(chan struct{}), make(chan api.ImageCatalogState, 1), make(chan struct{})
			var once sync.Once
			var releaseOnce, callbackOnce sync.Once
			unblock := func() { releaseOnce.Do(func() { close(release) }) }
			unblockCallback := func() { callbackOnce.Do(func() { close(finishCallback) }) }
			defer unblock()
			defer unblockCallback()
			_, err := a.StartImageCatalogContext(context.Background(), api.ImageCatalogRequest{ID: id, Path: root}, func(s api.ImageCatalogState) {
				if s.Discovery != nil && s.Discovery.Phase == scenario.phase && (scenario.phase == "discovering" && s.Discovery.Files == 0 || scenario.phase == "checking-images" && s.Discovery.Files == 2) {
					once.Do(func() { close(entered); <-release })
				}
			}, func(s api.ImageCatalogState) { completed <- s; <-finishCallback })
			if err != nil {
				t.Fatal(err)
			}
			select {
			case <-entered:
			case <-time.After(5 * time.Second):
				t.Fatal("search did not reach content")
			}
			if _, err := a.StartImageCatalogContext(context.Background(), api.ImageCatalogRequest{ID: strings.Repeat("b", 32), Path: root}, nil, nil); !errors.Is(err, ErrWorkBusy) {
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
				if _, err := a.CancelImageCatalog(ctx, id); !errors.Is(err, context.Canceled) {
					t.Fatalf("cancel wait: %v", err)
				}
			}
			unblock()
			select {
			case final := <-completed:
				if final.State != "cancelled" || final.Summary != nil {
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

func TestImageCatalogCacheRetirementAndFreshResultLifetime(t *testing.T) {
	a, root := imageCatalogFixture(t)
	for n := range 5 {
		ready := readyImageCatalog(t, a, root, fmt.Sprintf("%032x", n))
		if ready.Expires.Sub(a.Env.Now()) != imageCatalogLifetime {
			t.Fatal("result lifetime consumed by discovery")
		}
	}
	a.mu.Lock()
	count := 0
	var live *imageCatalogEntry
	for _, entry := range a.imageCatalogs {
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
	for _, entry := range a.imageCatalogs {
		if entry.result != nil || entry.expiry != nil || entry.bytes != 0 {
			t.Fatal("shutdown retained content proof")
		}
	}
}

func TestImageCatalogFailedDiscoveryReleasesLeaseAndCheckBoundsContentWork(t *testing.T) {
	a, root := imageCatalogFixture(t)
	badID := strings.Repeat("d", 32)
	if _, err := a.StartImageCatalogContext(context.Background(), api.ImageCatalogRequest{ID: badID, Path: filepath.Join(root, "absent")}, nil, nil); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	failed, err := a.ImageCatalog(ctx, badID, true)
	if err != nil || failed.State != "failed" || failed.Error == "" || failed.Summary != nil {
		t.Fatal("failed discovery", failed, err)
	}
	paths := []string{}
	for n := 0; n < 17; n++ {
		path := filepath.Join(root, fmt.Sprintf("large-%02d.png", n))
		file, err := os.Create(path)
		if err != nil {
			t.Fatal(err)
		}
		err = file.Truncate(32 << 20)
		closeErr := file.Close()
		if err != nil || closeErr != nil {
			t.Fatal(err, closeErr)
		}
		paths = append(paths, path)
	}
	id := strings.Repeat("c", 32)
	if _, err := a.StartImageCatalogContext(ctx, api.ImageCatalogRequest{ID: id, Path: root}, nil, nil); err != nil {
		t.Fatal(err)
	}
	ready, err := a.ImageCatalog(ctx, id, true)
	if err != nil || ready.State != "ready" {
		t.Fatal("next discovery failed", ready, err)
	}
	if _, err := a.CheckImageCatalog(ctx, id, paths); !errors.Is(err, ErrImageCatalogBatch) {
		t.Fatal("content byte limit ignored", err)
	}
	a.mu.Lock()
	entry := a.imageCatalogs[id]
	entry.state.Expires = a.Env.Now()
	a.mu.Unlock()
	if _, err := a.CheckImageCatalog(ctx, id, paths[:1]); !errors.Is(err, ErrNoImageCatalog) {
		t.Fatal("expired check admitted", err)
	}
}
