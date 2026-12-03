package app

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/storage"
)

func TestDropboxRegistrationChangesDuringCleanup(t *testing.T) {
	ctx := context.Background()
	physicalTemp, err := filepath.EvalSymlinks(os.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	t.Setenv("TMPDIR", physicalTemp)
	a, root := testApp(t)
	home := a.Env.Home()
	parent := filepath.Join(root, "Studio")
	team := filepath.Join(parent, "Deliveries")
	path := filepath.Join(team, "master.bin")
	neighbor := filepath.Join(parent, "Deliveries archive", "local.bin")
	write(t, path, 2<<20)
	write(t, neighbor, 2<<20)
	if _, err := a.Scan(ctx, ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	prepare := func(path string) *clean.Plan {
		t.Helper()
		p, err := a.PlanContext(ctx, clean.Request{Paths: []string{path}, Source: "ui"})
		if err != nil || len(p.Items) != 1 {
			t.Fatalf("plan %s: %+v %v", path, p, err)
		}
		return p
	}
	pending := prepare(path)
	oldParent := prepare(parent)
	approved := prepare(path)
	if _, err := a.Approve(approved.ID); err != nil {
		t.Fatal(err)
	}
	config := filepath.Join(home, ".dropbox", "info.json")
	if err := os.Mkdir(filepath.Dir(config), 0700); err != nil {
		t.Fatal(err)
	}
	data, err := json.Marshal(map[string]any{"personal": map[string]string{"path": filepath.Join(home, "Dropbox")}, "business": map[string]string{"path": team}})
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(config, data, 0600); err != nil {
		t.Fatal(err)
	}
	catalog, err := storage.Discover(ctx, home)
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, folder := range catalog.Folders {
		if folder.Path == team && folder.State == "observed" && folder.Origin == "dropbox-account" && folder.CleanupProtected {
			found = true
		}
	}
	if !found {
		t.Fatalf("missing registered folder: %+v", catalog)
	}
	list, err := a.Search(ctx, "master.bin", 10)
	if err != nil || len(list.Items) != 1 || !list.Items[0].CloudProtected {
		t.Fatalf("saved search: %+v %v", list, err)
	}
	for _, p := range []*clean.Plan{pending, oldParent} {
		if _, err := a.Approve(p.ID); !errors.Is(err, ErrReviewCloudRegistration) {
			t.Fatalf("stale approval: %v", err)
		}
	}
	if result, err := a.Execute(ctx, approved.ID, nil); !errors.Is(err, ErrReviewCloudRegistration) || result.Done != 0 {
		t.Fatalf("stale execution: %+v %v", result, err)
	}
	for _, target := range []string{parent, team, path} {
		if p := prepare(target); !strings.Contains(p.Items[0].Blocked, "cloud") {
			t.Fatalf("unprotected %s: %+v", target, p.Items)
		}
	}
	allowed := prepare(neighbor)
	if allowed.Items[0].Blocked != "" {
		t.Fatalf("unrelated file blocked: %+v", allowed.Items)
	}
	if _, err := a.Approve(allowed.ID); err != nil {
		t.Fatal(err)
	}
	// Access errors for an unrelated file keep their original recovery path.
	pendingNeighbor := prepare(neighbor)
	holding := filepath.Dir(neighbor) + ".held"
	if err := os.Rename(filepath.Dir(neighbor), holding); err != nil {
		t.Fatal(err)
	}
	_, checkErr := a.Approve(pendingNeighbor.ID)
	if err := os.Rename(holding, filepath.Dir(neighbor)); err != nil {
		t.Fatal(err)
	}
	if !errors.Is(checkErr, ErrReviewItemUnavailable) {
		t.Fatalf("missing neighbor reported as cloud: %v", checkErr)
	}
	result, err := a.Execute(ctx, allowed.ID, nil)
	if err != nil || result.Done != 1 || len(result.Ops) != 1 {
		t.Fatalf("local cleanup: %+v %v", result, err)
	}
	if err := a.Undo(result.Ops[0].ID); err != nil {
		t.Fatal(err)
	}
	pendingNeighbor = prepare(neighbor)
	if err := os.WriteFile(config, []byte("{"), 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(pendingNeighbor.ID); !errors.Is(err, ErrReviewCloudRegistration) {
		t.Fatalf("approval with unreadable account registration: %v", err)
	}
	if p := prepare(neighbor); !strings.Contains(p.Items[0].Blocked, "verify Dropbox") {
		t.Fatalf("missing reason for held review: %+v", p.Items)
	}
	if err := os.WriteFile(config, data, 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Approve(pendingNeighbor.ID); err != nil {
		t.Fatal(err)
	}
	for _, file := range []string{path, neighbor} {
		b, err := os.ReadFile(file)
		if err != nil || !bytes.Equal(b, make([]byte, 2<<20)) {
			t.Fatalf("fixture contents changed: %s %v", file, err)
		}
	}
}
