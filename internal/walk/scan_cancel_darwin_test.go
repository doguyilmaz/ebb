package walk

import (
	"context"
	"errors"
	"syscall"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/tree"
)

type heldDirectoryReader struct {
	entered chan struct{}
	resume  chan struct{}
}

func (r heldDirectoryReader) readDir(s *Session, _ job, _ *batch) error {
	close(r.entered)
	<-r.resume
	return s.ctx.Err()
}

// Hold the first reader so cancellation starts with the exact same number of
// pending jobs. All jobs hold references to one real directory descriptor.
func startWithQueuedDirectories(t testing.TB, root string, count int) (*Session, context.CancelFunc, chan struct{}) {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	s := newSession(ctx, Options{Threads: 1}, tree.New(root), root, root)
	fd, err := syscall.Open(root, syscall.O_RDONLY|syscall.O_DIRECTORY|syscall.O_CLOEXEC, 0)
	if err != nil {
		cancel()
		t.Fatal(err)
	}
	parent, ok := s.keep(fd)
	if !ok {
		syscall.Close(fd)
		cancel()
		t.Fatal("could not hold the fixture directory")
	}
	parent.refs.Add(int32(count - 1))
	jobs := make([]job, count)
	for i := range jobs {
		jobs[i] = job{path: root, child: "owned", dir: s.t.Root(), parent: parent}
	}
	reader := heldDirectoryReader{entered: make(chan struct{}), resume: make(chan struct{})}
	benchReader = reader
	s.run(jobs)
	benchReader = nil
	<-reader.entered
	return s, cancel, reader.resume
}

func TestStopDiscardsQueuedDirectoriesBeforeInflightReadFinishes(t *testing.T) {
	s, cancel, resume := startWithQueuedDirectories(t, t.TempDir(), 1024)
	defer func() {
		cancel()
		close(resume)
		if _, err := s.Wait(); !errors.Is(err, context.Canceled) {
			t.Errorf("stopped scan returned %v", err)
		}
		if got := s.openFDs.Load(); got != 0 {
			t.Errorf("%d directory descriptors still open after Wait", got)
		}
	}()

	s.q.mu.Lock()
	parent := s.q.jobs[0].parent
	s.q.mu.Unlock()
	cancel()
	deadline := time.Now().Add(time.Second)
	for parent.refs.Load() != 1 && time.Now().Before(deadline) {
		time.Sleep(time.Millisecond)
	}
	if got := parent.refs.Load(); got != 1 {
		t.Errorf("stopping while one reader is in flight left %d directory references", got)
	}
	select {
	case <-s.done:
		t.Error("scan reported completion before its reader released the descriptor")
	default:
	}
}

func BenchmarkStopQueuedDirectories(b *testing.B) {
	root := b.TempDir()
	b.ReportAllocs()
	for b.Loop() {
		b.StopTimer()
		s, cancel, resume := startWithQueuedDirectories(b, root, 250_000)
		b.StartTimer()
		cancel()
		close(resume)
		if _, err := s.Wait(); !errors.Is(err, context.Canceled) || s.openFDs.Load() != 0 {
			b.Fatalf("scan error=%v, open=%d", err, s.openFDs.Load())
		}
	}
}
