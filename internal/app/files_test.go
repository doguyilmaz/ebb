package app

import (
	"context"
	"errors"
	"testing"
	"testing/synctest"

	"github.com/doguyilmaz/ebb/internal/api"
)

func TestCanceledLargeFilesReleasesItsWaitForTheSavedScan(t *testing.T) {
	a := searchFixture(t, 3)
	if _, err := a.saveLast(a.cur); err != nil {
		t.Fatal(err)
	}
	fresh := &App{Env: a.Env}
	synctest.Test(t, func(t *testing.T) {
		loads, reading, release := holdReads(t)
		ctx, cancel := context.WithCancel(context.Background())
		defer cancel()
		type reply struct {
			result api.FilesResponse
			err    error
		}
		request := func(ctx context.Context) <-chan reply {
			done := make(chan reply, 1)
			go func() {
				got, err := fresh.FilesContext(ctx, "/scan", 4096, 0, 2)
				done <- reply{got, err}
			}()
			return done
		}
		abandoned := request(ctx)
		<-reading
		active := request(context.Background())
		cancel()
		synctest.Wait()
		select {
		case got := <-abandoned:
			if !errors.Is(got.err, context.Canceled) || len(got.result.Items) != 0 {
				t.Errorf("abandoned query returned %+v", got)
			}
		default:
			t.Error("abandoned query still waited for the shared read")
		}
		close(release)
		got := <-active
		if got.err != nil || len(got.result.Items) != 2 || got.result.Path != "/scan" {
			t.Errorf("active query returned %+v", got)
		}
		<-fresh.BeginShutdown()
		if loads.Load() != 1 {
			t.Errorf("opened the same saved scan %d times", loads.Load())
		}
	})
}
