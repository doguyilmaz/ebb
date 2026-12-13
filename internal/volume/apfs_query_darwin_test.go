package volume

import (
	"context"
	"syscall"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/sys"
)

type pendingAPFS struct {
	*sys.Fake
	started chan struct{}
	stopped chan struct{}
}

func (e *pendingAPFS) Run(ctx context.Context, dir, name string, args ...string) ([]byte, error) {
	close(e.started)
	<-ctx.Done()
	close(e.stopped)
	return nil, ctx.Err()
}

func TestClosingAPFSQueryCancelsAndJoinsTool(t *testing.T) {
	root := t.TempDir()
	env := &pendingAPFS{&sys.Fake{HomeDir: root}, make(chan struct{}), make(chan struct{})}
	ctx, cancel := context.WithTimeout(t.Context(), 5*time.Second)
	defer cancel()
	q := StartAPFSQuery(ctx, env, root)
	if q == nil {
		t.Skip("temporary volume has no APFS container hint")
	}
	defer q.Close()
	select {
	case <-env.started:
	case <-ctx.Done():
		t.Fatal("query did not start")
	}
	q.Close()
	select {
	case <-env.stopped:
	default:
		t.Fatal("query returned before its process stopped")
	}
	if ctx.Err() != nil {
		t.Fatal("closing a query canceled or outlived its scan")
	}
}

func TestInspectUsesAPFSResultOnlyForSameMount(t *testing.T) {
	root := t.TempDir()
	var st syscall.Statfs_t
	if err := syscall.Statfs(root, &st); err != nil {
		t.Fatal(err)
	}
	for _, change := range []string{"none", "device", "filesystem", "failed"} {
		t.Run(change, func(t *testing.T) {
			q := &APFSQuery{mount: st, result: Breakdown{Capacity: 123, DataUsed: 100}}
			switch change {
			case "device":
				q.mount.Mntfromname[0] ^= 1
			case "filesystem":
				q.mount.Fsid.Val[0] ^= 1
			case "failed":
				q.result = Breakdown{}
			}
			queries := 0
			env := &sys.Fake{HomeDir: root, RunFn: func(dir, name string, args ...string) ([]byte, error) {
				if name == "diskutil" {
					queries++
				}
				return nil, sys.ErrSandbox
			}}
			b, err := Inspect(t.Context(), env, root, q)
			if err != nil {
				t.Fatal(err)
			}
			if change == "none" {
				if b.DataUsed != 100 || queries != 0 {
					t.Fatal("did not reuse matching query")
				}
			} else {
				if b.Capacity != fromStatfs(&st).Capacity || b.DataUsed == 100 {
					t.Fatal("stale or incomplete volume accounting")
				}
				if change != "failed" && queries != 1 {
					t.Fatal("did not inspect replacement mount")
				}
			}
		})
	}
}
