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
	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func presenceRelease(t *testing.T, channel chan struct{}) func() {
	t.Helper()
	var once sync.Once
	release := func() { once.Do(func() { close(channel) }) }
	t.Cleanup(release)
	return release
}

func BenchmarkAppPresenceRefresh(b *testing.B) {
	home, away := b.TempDir(), b.TempDir()
	env := &sys.Fake{HomeDir: home, GOOS: "darwin", Time: time.Now(), Envs: map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"}}
	a, err := New(env)
	if err != nil {
		b.Fatal(err)
	}
	b.Cleanup(func() { <-a.BeginShutdown() })
	var paths []string
	for i := range 128 {
		path := filepath.Join(home, "Applications", fmt.Sprintf("Studio-%03d.app", i))
		if err := os.MkdirAll(filepath.Join(path, "Contents"), 0o700); err != nil {
			b.Fatal(err)
		}
		data := fmt.Sprintf(`<plist><dict><key>CFBundleIdentifier</key><string>org.example.Studio%d</string><key>CFBundleName</key><string>Studio</string></dict></plist>`, i)
		if err := os.WriteFile(filepath.Join(path, "Contents/Info.plist"), []byte(data), 0o600); err != nil {
			b.Fatal(err)
		}
		paths = append(paths, path)
	}
	id := strings.Repeat("9", 32)
	if _, err := a.StartAppPresence(context.Background(), api.AppPresenceRequest{ID: id}); err != nil {
		b.Fatal(err)
	}
	for _, path := range paths[:64] {
		if err := os.Rename(path, filepath.Join(away, filepath.Base(path))); err != nil {
			b.Fatal(err)
		}
	}
	if state, err := a.RefreshAppPresence(context.Background(), id); err != nil || len(state.Candidates) != 64 {
		b.Fatalf("benchmark pending records: %d %v", len(state.Candidates), err)
	}
	b.ReportAllocs()
	b.ResetTimer()
	for range b.N {
		if state, err := a.RefreshAppPresence(context.Background(), id); err != nil || len(state.Candidates) != 64 {
			b.Fatalf("refresh: %d %v", len(state.Candidates), err)
		}
	}
	b.StopTimer()
	a.mu.Lock()
	charge := a.appPresence[id].history.RetainedBytes()
	a.mu.Unlock()
	b.ReportMetric(float64(charge), "retained-charge-B")
}

func startPresence(t *testing.T, a *App, id string) api.AppPresenceState {
	t.Helper()
	state, err := a.StartAppPresence(context.Background(), api.AppPresenceRequest{ID: id})
	if err != nil || state.State != "watching" || state.Checked == nil {
		t.Fatalf("start presence: %+v %v", state, err)
	}
	return state
}

func TestAppPresenceRetainsPendingThroughPartialReadsWithoutChangingFiles(t *testing.T) {
	a, path, data := inspectionApp(t)
	id := strings.Repeat("a", 32)
	startPresence(t, a, id)
	if err := os.Rename(path, filepath.Join(t.TempDir(), "Moved.app")); err != nil {
		t.Fatal(err)
	}
	state, err := a.RefreshAppPresence(context.Background(), id)
	if err != nil || len(state.Candidates) != 1 || state.Candidates[0].State != "missing" {
		t.Fatalf("missing: %+v %v", state, err)
	}
	candidate := state.Candidates[0].ID
	state.Candidates[0].Application.Name = "public mutation"
	again, err := a.RefreshAppPresence(context.Background(), id)
	if err != nil || len(again.Candidates) != 1 || again.Candidates[0].ID != candidate || again.Candidates[0].Application.Name == "public mutation" {
		t.Fatalf("pending: %+v %v", again, err)
	}
	broken := filepath.Join(filepath.Dir(path), "Broken.app")
	if err := os.Mkdir(broken, 0o700); err != nil {
		t.Fatal(err)
	}
	partial, err := a.RefreshAppPresence(context.Background(), id)
	if err != nil || partial.State != "needs-refresh" || len(partial.Issues) == 0 || len(partial.Candidates) != 1 || partial.Candidates[0].ID != candidate || !partial.Checked.Equal(*again.Checked) {
		t.Fatalf("partial: %+v %v", partial, err)
	}
	dismissed, err := a.DismissAppPresence(id, candidate)
	if err != nil || len(dismissed.Candidates) != 0 {
		t.Fatalf("dismiss: %+v %v", dismissed, err)
	}
	if err := os.Remove(broken); err != nil {
		t.Fatal(err)
	}
	again, err = a.RefreshAppPresence(context.Background(), id)
	if err != nil || again.State != "watching" || len(again.Candidates) != 0 {
		t.Fatalf("dismissal resurrected: %+v %v", again, err)
	}
	if bytes, err := os.ReadFile(data); err != nil || len(bytes) != 512 {
		t.Fatal("observation changed user data", err)
	}
	if _, err := a.Last(); !errors.Is(err, ErrNeverScanned) {
		t.Fatal("observation created a disk scan", err)
	}
}

func TestAppPresenceExpiryResetConfigurationAndStaleCallbackOwnership(t *testing.T) {
	a, _, data := inspectionApp(t)
	id := strings.Repeat("b", 32)
	startPresence(t, a, id)
	a.mu.Lock()
	entry := a.appPresence[id]
	timer := entry.expiry
	entry.expires = a.Env.Now().Add(20 * time.Minute)
	a.mu.Unlock()
	state, err := a.AppPresence(id, true)
	if err != nil || !state.Expires.Equal(a.Env.Now().Add(appPresenceLifetime)) {
		t.Fatalf("keepalive: %+v %v", state, err)
	}
	a.mu.Lock()
	sameTimer := entry.expiry == timer
	entry.expires = a.Env.Now().Add(-time.Second)
	a.mu.Unlock()
	if !sameTimer {
		t.Fatal("keepalive allocated a replacement timer")
	}
	a.expireAppPresence(entry)
	a.mu.Lock()
	released := entry.expiry == nil && entry.history.Checked().IsZero() && a.appPresence[id] == nil
	a.mu.Unlock()
	if !released {
		t.Fatal("expiry retained timer/history/session")
	}
	startPresence(t, a, id)
	a.expireAppPresence(entry)
	if _, err := a.AppPresence(id, false); err != nil {
		t.Fatal("stale expiry retired the replacement owner", err)
	}
	settings := a.Settings()
	settings.Protect = append(settings.Protect, data)
	if _, err := a.SaveSettings(settings); err != nil {
		t.Fatal(err)
	}
	if _, err := a.AppPresence(id, false); !errors.Is(err, ErrAppPresenceChanged) {
		t.Fatal("changed configuration kept history", err)
	}
	if _, err := a.AppPresence(id, false); !errors.Is(err, ErrNoAppPresence) {
		t.Fatal("retired configuration remained reachable", err)
	}
}

func TestAppPresenceCancelledStartsCannotPublishOrGrowInflightReads(t *testing.T) {
	a, _, _ := inspectionApp(t)
	ids := []string{strings.Repeat("c", 32), strings.Repeat("d", 32)}
	entered, release := make(chan struct{}, 2), make(chan struct{})
	releaseRead := presenceRelease(t, release)
	results := make(chan error, 2)
	read := func(ctx context.Context, source apps.CatalogueSource) (apps.Catalogue, error) {
		c, err := source.Read(ctx)
		entered <- struct{}{}
		<-release
		return c, err
	}
	for _, id := range ids {
		go func() {
			_, err := a.startAppPresence(context.Background(), api.AppPresenceRequest{ID: id}, read)
			results <- err
		}()
	}
	for range ids {
		select {
		case <-entered:
		case <-time.After(5 * time.Second):
			t.Fatal("read did not enter")
		}
	}
	for _, id := range ids {
		if err := a.StopAppPresence(id); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := a.StartAppPresence(context.Background(), api.AppPresenceRequest{ID: strings.Repeat("e", 32)}); !errors.Is(err, ErrWorkBusy) {
		t.Fatal("retired in-flight readers bypassed capacity", err)
	}
	for _, id := range ids {
		if _, err := a.StartAppPresence(context.Background(), api.AppPresenceRequest{ID: id}); !errors.Is(err, ErrNoAppPresence) {
			t.Fatal("cancel overtaken by late start", err)
		}
	}
	releaseRead()
	for range ids {
		select {
		case err := <-results:
			if !errors.Is(err, ErrNoAppPresence) {
				t.Fatal("cancelled read published", err)
			}
		case <-time.After(5 * time.Second):
			t.Fatal("retired read did not drain")
		}
	}
	a.mu.Lock()
	retained := len(a.appPresence)
	reads := a.presenceReads
	a.mu.Unlock()
	if retained != 0 || reads != 0 {
		t.Fatalf("retired readers retained owners: %d %d", retained, reads)
	}
	startPresence(t, a, strings.Repeat("f", 32))
	if err := a.StopAppPresence(strings.Repeat("1", 32)); err != nil {
		t.Fatal(err)
	}
	if _, err := a.StartAppPresence(context.Background(), api.AppPresenceRequest{ID: strings.Repeat("1", 32)}); !errors.Is(err, ErrNoAppPresence) {
		t.Fatal("cancel-before-start was ignored", err)
	}
}

func TestAppPresenceBusyReadRejectsLateMutationAndShutdownDrains(t *testing.T) {
	a, path, _ := inspectionApp(t)
	id := strings.Repeat("2", 32)
	initial := startPresence(t, a, id)
	if err := os.Rename(path, filepath.Join(t.TempDir(), "Moved.app")); err != nil {
		t.Fatal(err)
	}
	entered, release := make(chan struct{}), make(chan struct{})
	releaseRead := presenceRelease(t, release)
	result := make(chan error, 1)
	read := func(ctx context.Context, source apps.CatalogueSource) (apps.Catalogue, error) {
		c, err := source.Read(ctx)
		close(entered)
		<-release
		return c, err
	}
	go func() { _, err := a.refreshAppPresence(context.Background(), id, read); result <- err }()
	select {
	case <-entered:
	case <-time.After(5 * time.Second):
		t.Fatal("read did not enter")
	}
	if _, err := a.RefreshAppPresence(context.Background(), id); !errors.Is(err, ErrWorkBusy) {
		t.Fatal("overlapping read admitted", err)
	}
	if state, err := a.AppPresence(id, false); err != nil || state.State != "refreshing" {
		t.Fatalf("read state: %+v %v", state, err)
	}
	a.mu.Lock()
	finish, err := a.reserveWorkLocked()
	a.mu.Unlock()
	if err != nil {
		t.Fatal(err)
	}
	finish() // The complete task falls between the captured read and publication.
	releaseRead()
	if err := <-result; !errors.Is(err, ErrWorkBusy) {
		t.Fatal("mid-read mutation published stale presence", err)
	}
	a.mu.Lock()
	a.workActive = false
	a.mu.Unlock()
	state, err := a.AppPresence(id, false)
	if err != nil || len(state.Candidates) != 0 || !state.Checked.Equal(*initial.Checked) {
		t.Fatalf("late read changed baseline: %+v %v", state, err)
	}
	entered, release = make(chan struct{}), make(chan struct{})
	releaseRead = presenceRelease(t, release)
	cancelled := make(chan struct{})
	read = func(ctx context.Context, source apps.CatalogueSource) (apps.Catalogue, error) {
		close(entered)
		<-ctx.Done()
		close(cancelled)
		<-release
		return apps.Catalogue{}, ctx.Err()
	}
	go func() { _, err := a.refreshAppPresence(context.Background(), id, read); result <- err }()
	select {
	case <-entered:
	case <-time.After(5 * time.Second):
		t.Fatal("shutdown read did not enter")
	}
	drained := a.BeginShutdown()
	select {
	case <-cancelled:
	case <-time.After(5 * time.Second):
		t.Fatal("shutdown did not cancel read")
	}
	select {
	case <-drained:
		t.Fatal("shutdown declared drain while native read was held")
	default:
	}
	releaseRead()
	select {
	case <-drained:
	case <-time.After(5 * time.Second):
		t.Fatal("shutdown did not drain")
	}
	if err := <-result; !errors.Is(err, ErrNoAppPresence) {
		t.Fatal("shutdown read published", err)
	}
	a.mu.Lock()
	remaining := len(a.appPresence)
	reads := a.presenceReads
	a.mu.Unlock()
	if remaining != 0 || reads != 0 {
		t.Fatal("shutdown retained presence owners")
	}
}
