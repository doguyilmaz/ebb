package volume

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/fsevents"
)

func TestCurrentCapacityVerifiesVolumeAndNeverFollowsRootSymlink(t *testing.T) {
	root := t.TempDir()
	uuid := fsevents.UUID(root)
	if uuid == "" {
		t.Skip("fixture volume has no FSEvents identity")
	}
	value, err := ReadCurrent(context.Background(), root, uuid)
	if err != nil || value.Capacity == 0 || value.Free > value.Capacity || value.Used != value.Capacity-value.Free {
		t.Fatalf("invalid live capacity: %+v %v", value, err)
	}
	for _, identity := range []string{"", "different-volume"} {
		if _, err := ReadCurrent(context.Background(), root, identity); !errors.Is(err, ErrCurrentUnavailable) {
			t.Fatalf("identity %q accepted: %v", identity, err)
		}
	}
	link := filepath.Join(t.TempDir(), "replaced-root")
	if err := os.Symlink(root, link); err != nil {
		t.Fatal(err)
	}
	for _, path := range []string{link, filepath.Join(root, "disconnected")} {
		if _, err := ReadCurrent(context.Background(), path, uuid); !errors.Is(err, ErrCurrentUnavailable) {
			t.Fatalf("unavailable root %q accepted: %v", path, err)
		}
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := ReadCurrent(ctx, root, uuid); !errors.Is(err, context.Canceled) {
		t.Fatalf("canceled read: %v", err)
	}
}

func BenchmarkCurrentCapacity(b *testing.B) {
	root := b.TempDir()
	uuid := fsevents.UUID(root)
	if uuid == "" {
		b.Skip("fixture volume has no FSEvents identity")
	}
	b.ReportAllocs()
	b.ResetTimer()
	for b.Loop() {
		if _, err := ReadCurrent(context.Background(), root, uuid); err != nil {
			b.Fatal(err)
		}
	}
}
