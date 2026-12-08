package clean

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"golang.org/x/sys/unix"

	"github.com/doguyilmaz/ebb/internal/finding"
)

func TestExecuteDeleteFailureLeavesTheRestInPlace(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root removes locked files")
	}
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "w", "cache")
	locked := filepath.Join(target, "kept", "f")
	mkfile(t, locked, 1<<20)
	mkfile(t, filepath.Join(target, "rw", "g"), 1<<20)
	p := planFor(t, env, target, finding.Regenerable)
	if err := unix.Chflags(locked, unix.UF_IMMUTABLE); err != nil {
		t.Skip("this volume has no locked files")
	}
	t.Cleanup(func() {
		filepath.WalkDir(filepath.Join(home, "w"), func(p string, d os.DirEntry, err error) error {
			if err == nil && !d.IsDir() {
				unix.Chflags(p, 0)
			}
			return nil
		})
	})
	var failed string
	res, err := executor(env).Execute(context.Background(), p, func(e Event) {
		if e.State == "failed" {
			failed = e.Err
		}
	})
	if err != nil || res.Failed != 1 {
		t.Fatalf("%+v %v", res, err)
	}
	des, _ := os.ReadDir(filepath.Join(home, "w"))
	for _, d := range des {
		if strings.HasPrefix(d.Name(), ".ebb-delete-") {
			t.Fatalf("what could not be removed hides in %s", d.Name())
		}
	}
	if !exists(locked) || strings.Contains(failed, ".ebb-delete-") || !strings.Contains(failed, "operation not permitted") {
		t.Fatalf("the rest stays at %s (%v), failure reads %q", target, exists(locked), failed)
	}
}
