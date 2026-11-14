package cli

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
)

func savedSearchTree(t *testing.T) {
	t.Helper()
	home := t.TempDir()
	t.Setenv(sys.HomeEnv, home)
	t.Setenv(sys.SandboxEnv, "1")
	tr := tree.New("/scan")
	tr.Write(func(w *tree.Writer) {
		w.AddFile(tr.Root(), []byte("cache-first"), tree.KindFile, 8192, 8192, 8192, 1, 0)
		w.AddFile(tr.Root(), []byte("cache-larger"), tree.KindFile, 8193, 8193, 8193, 1, 0)
	})
	var buf bytes.Buffer
	if err := tr.Save(&buf); err != nil {
		t.Fatal(err)
	}
	dir := sys.StateDir(sys.Real())
	if err := state.WriteAtomic(filepath.Join(dir, "last.tree"), buf.Bytes(), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := state.SaveJSON(filepath.Join(dir, "last.json"), &app.ScanResult{}); err != nil {
		t.Fatal(err)
	}
}

func TestFindRanksExactAllocatedBytes(t *testing.T) {
	savedSearchTree(t)
	var out bytes.Buffer
	command := newFindCmd(&globals{json: true})
	command.SetOut(&out)
	command.SetArgs([]string{"cache", "-n", "1"})
	if err := command.Execute(); err != nil {
		t.Fatal(err)
	}
	var items []item
	if err := json.Unmarshal(out.Bytes(), &items); err != nil {
		t.Fatal(err)
	}
	if len(items) != 1 || items[0].Name != "cache-larger" {
		t.Fatalf("sub-KiB size difference lost: %+v", items)
	}
}

func TestFindForwardsCommandCancellation(t *testing.T) {
	savedSearchTree(t)
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	command := newFindCmd(&globals{json: true})
	command.SetArgs([]string{"cache"})
	if err := command.ExecuteContext(ctx); !errors.Is(err, context.Canceled) {
		t.Fatalf("command cancellation not forwarded: %v", err)
	}
}
