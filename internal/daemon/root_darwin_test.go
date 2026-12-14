package daemon

import (
	"context"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/server"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestScheduledFullScanRejectsReplacedFolder(t *testing.T) {
	a, env, _, root := sandbox(t)
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	identity, err := walk.CaptureScanRootIdentity(ctx, root)
	if err != nil {
		t.Fatal(err)
	}
	saved, err := a.Scan(ctx, app.ScanOptions{Root: root, ExpectedRootIdentity: identity, Full: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(root, root+"-original"); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(root, 0700); err != nil {
		t.Fatal(err)
	}
	env.Time = env.Time.Add(2 * time.Hour)
	log := new(logBuf)
	d := &daemon{a: a, s: server.New(a, "test", "tok"), dir: sys.StateDir(env), opt: Options{Out: log}, access: func(string) bool { return true }}
	d.check(ctx)
	waitScan(t, a)
	last, err := a.Last()
	if err != nil || last.Meta.ID != saved.Meta.ID {
		t.Fatalf("saved scan replaced: %v", err)
	}
	waitLog(t, log, "full scan failed", 1)
}
