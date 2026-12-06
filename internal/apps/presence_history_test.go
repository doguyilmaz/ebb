package apps

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func historyUpdate(t testing.TB, history PresenceHistory, catalogue Catalogue, now time.Time) PresenceHistory {
	t.Helper()
	updated, err := history.Updated(context.Background(), catalogue, now)
	if err != nil {
		t.Fatal(err)
	}
	return updated
}

func TestPresenceHistoryRetainsPendingRecordsAndResolvesReturns(t *testing.T) {
	root := filepath.Join(t.TempDir(), "Applications")
	path := catalogueBundle(t, root, "Studio.app", "com.example.Studio")
	source := CatalogueSource{Directories: []string{root}}
	now := time.Now()
	history, err := NewPresenceHistory(presenceCatalogue(t, source), now)
	if err != nil {
		t.Fatal(err)
	}
	away := filepath.Join(t.TempDir(), "Moved.app")
	if err := os.Rename(path, away); err != nil {
		t.Fatal(err)
	}
	missing := presenceCatalogue(t, source)
	history = historyUpdate(t, history, missing, now.Add(time.Second))
	first := history.Candidates(now.Add(time.Second))
	if len(first) != 1 || len(first[0].ID) != 32 || first[0].State != "missing" {
		t.Fatalf("pending: %+v", first)
	}
	old := history
	history = historyUpdate(t, history, missing, now.Add(2*time.Second))
	again := history.Candidates(now.Add(2 * time.Second))
	if len(again) != 1 || again[0].ID != first[0].ID || !again[0].Detected.Equal(first[0].Detected) || !again[0].Checked.After(first[0].Checked) {
		t.Fatalf("pending record was lost/replaced: %+v", again)
	}
	if !old.Candidates(now.Add(2 * time.Second))[0].Checked.Equal(first[0].Checked) {
		t.Fatal("update mutated earlier history")
	}
	observation, err := history.CandidateObservation(first[0].ID, now.Add(2*time.Second))
	if err != nil {
		t.Fatal(err)
	}
	changes, err := observation.Compare(context.Background(), missing)
	if err != nil || len(changes) != 1 || changes[0].Kind != "missing" {
		t.Fatalf("private retained observation: %+v %v", changes, err)
	}
	// An unavailable parent blocks the same record, rather than creating or
	// losing a disappearance on every refresh.
	parentAway := filepath.Join(t.TempDir(), "Applications")
	if err := os.Rename(root, parentAway); err != nil {
		t.Fatal(err)
	}
	history = historyUpdate(t, history, presenceCatalogue(t, source), now.Add(3*time.Second))
	if values := history.Candidates(now.Add(3 * time.Second)); len(values) != 1 || values[0].ID != first[0].ID || values[0].State != "unavailable" {
		t.Fatalf("unavailable parent: %+v", values)
	}
	if err := os.Rename(parentAway, root); err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(away, filepath.Join(root, "Renamed.app")); err != nil {
		t.Fatal(err)
	}
	history = historyUpdate(t, history, presenceCatalogue(t, source), now.Add(4*time.Second))
	if len(history.Candidates(now.Add(4*time.Second))) != 0 {
		t.Fatal("returned/moved app retained a missing record")
	}
}

func TestPresenceHistoryDismissalExpiryAndPublicJSONCannotRestoreAuthority(t *testing.T) {
	root := t.TempDir()
	path := catalogueBundle(t, root, "Studio.app", "com.example.Studio")
	source := CatalogueSource{Directories: []string{root}}
	now := time.Now()
	history, err := NewPresenceHistory(presenceCatalogue(t, source), now)
	if err != nil {
		t.Fatal(err)
	}
	away := filepath.Join(t.TempDir(), "Studio.app")
	if err := os.Rename(path, away); err != nil {
		t.Fatal(err)
	}
	current := presenceCatalogue(t, source)
	history = historyUpdate(t, history, current, now.Add(time.Second))
	first := history.Candidates(now.Add(time.Second))[0]
	dismissed, err := history.Dismiss(first.ID, now.Add(2*time.Second))
	if err != nil {
		t.Fatal(err)
	}
	dismissed = historyUpdate(t, dismissed, current, now.Add(3*time.Second))
	if len(dismissed.Candidates(now.Add(3*time.Second))) != 0 {
		t.Fatal("dismissal resurrected on unchanged read")
	}
	if _, err := dismissed.CandidateObservation(first.ID, now.Add(3*time.Second)); !errors.Is(err, ErrPresenceCandidate) {
		t.Fatal("dismissed handle remained valid")
	}
	if _, err := history.CandidateObservation(first.ID, first.Expires); !errors.Is(err, ErrPresenceCandidate) {
		t.Fatal("expired handle remained valid")
	}
	if len(history.Candidates(first.Expires)) != 0 {
		t.Fatal("expired record remained visible")
	}
	pruned := history.Pruned(first.Expires)
	if len(pruned.pending) != 0 || pruned.RetainedBytes() >= history.RetainedBytes() || !pruned.Checked().Equal(history.Checked()) {
		t.Fatal("quiet pruning retained expired metadata or changed baseline")
	}
	if err := os.Rename(away, path); err != nil {
		t.Fatal(err)
	}
	dismissed = historyUpdate(t, dismissed, presenceCatalogue(t, source), now.Add(4*time.Second))
	if err := os.Rename(path, away); err != nil {
		t.Fatal(err)
	}
	dismissed = historyUpdate(t, dismissed, presenceCatalogue(t, source), now.Add(5*time.Second))
	if values := dismissed.Candidates(now.Add(5 * time.Second)); len(values) != 1 || values[0].ID == first.ID {
		t.Fatal("new disappearance did not receive a new handle")
	}
	data, err := json.Marshal(history)
	if err != nil {
		t.Fatal(err)
	}
	var decoded PresenceHistory
	if err := json.Unmarshal(data, &decoded); err != nil {
		t.Fatal(err)
	}
	if _, err := decoded.Updated(context.Background(), current, now.Add(6*time.Second)); err == nil {
		t.Fatal("JSON minted helper-owned history")
	}
	values := history.Candidates(now.Add(2 * time.Second))
	values[0].Application.Name = "public mutation"
	if history.Candidates(now.Add(2 * time.Second))[0].Application.Name == "public mutation" {
		t.Fatal("public report was borrowed")
	}
}

func TestPresenceHistoryRejectsPartialChangedRecipeCancelledAndOverflowReads(t *testing.T) {
	root, away := t.TempDir(), t.TempDir()
	source := CatalogueSource{Directories: []string{root}}
	for i := range maxPresenceCandidates + 1 {
		catalogueBundle(t, root, fmtCatalogueName(i), fmt.Sprintf("org.example.Studio%d", i))
	}
	now := time.Now()
	before := presenceCatalogue(t, source)
	history, err := NewPresenceHistory(before, now)
	if err != nil {
		t.Fatal(err)
	}
	for _, app := range before.Bundles {
		if err := os.Rename(app.Path, filepath.Join(away, filepath.Base(app.Path))); err != nil {
			t.Fatal(err)
		}
	}
	current := presenceCatalogue(t, source)
	if _, err := history.Updated(context.Background(), current, now.Add(time.Second)); !errors.Is(err, ErrPresenceHistoryFull) {
		t.Fatalf("overflow: %v", err)
	}
	if len(history.Candidates(now.Add(time.Second))) != 0 || !history.Checked().Equal(now) {
		t.Fatal("failed update mutated history")
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := history.Updated(ctx, before, now.Add(time.Second)); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancel: %v", err)
	}
	if _, err := history.Updated(context.Background(), before, now.Add(-time.Second)); err == nil {
		t.Fatal("out-of-order observation accepted")
	}
	changed := presenceCatalogue(t, CatalogueSource{Directories: []string{root, t.TempDir()}})
	if _, err := history.Updated(context.Background(), changed, now.Add(time.Second)); err == nil {
		t.Fatal("changed recipe accepted")
	}
	if err := os.Mkdir(filepath.Join(root, "Broken.app"), 0o700); err != nil {
		t.Fatal(err)
	}
	partial, err := source.Read(context.Background())
	if err != nil || partial.Complete {
		t.Fatalf("partial fixture: %v", err)
	}
	if _, err := history.Updated(context.Background(), partial, now.Add(time.Second)); err == nil {
		t.Fatal("partial read advanced baseline")
	}
	if history.RetainedBytes() == 0 || history.RetainedBytes() > maxPresenceHistoryBytes {
		t.Fatal("invalid history retention charge")
	}
}

func BenchmarkPendingPresenceHistory(b *testing.B) {
	root, away := b.TempDir(), b.TempDir()
	source := CatalogueSource{Directories: []string{root}}
	for i := range 128 {
		catalogueBundle(b, root, fmtCatalogueName(i), fmt.Sprintf("org.example.Studio%d", i))
	}
	now := time.Now()
	before := presenceCatalogue(b, source)
	history, err := NewPresenceHistory(before, now)
	if err != nil {
		b.Fatal(err)
	}
	for _, app := range before.Bundles[:64] {
		if err := os.Rename(app.Path, filepath.Join(away, filepath.Base(app.Path))); err != nil {
			b.Fatal(err)
		}
	}
	current := presenceCatalogue(b, source)
	history = historyUpdate(b, history, current, now.Add(time.Second))
	if len(history.Candidates(now.Add(time.Second))) != 64 {
		b.Fatal("benchmark pending records missing")
	}
	b.ReportAllocs()
	b.ResetTimer()
	for range b.N {
		if _, err := history.Updated(context.Background(), current, now.Add(2*time.Second)); err != nil {
			b.Fatal(err)
		}
	}
}
