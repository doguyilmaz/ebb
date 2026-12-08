package server

import (
	"context"
	"fmt"
	"net/http/httptest"
	"sync"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
)

func TestEventOverflowRequiresResyncWithoutBlockingOtherSubscribers(t *testing.T) {
	h := newHub()
	slow, fast, legacy := h.subscribeResync(true), h.subscribeResync(true), h.subscribe()
	defer h.unsubscribe(slow)
	defer h.unsubscribe(fast)
	defer h.unsubscribe(legacy)
	for i := range 2000 {
		e := event{api.EventPlansChanged, []byte(fmt.Sprint(i))}
		h.publish(e)
		if got := <-fast; got.name != e.name || string(got.data) != string(e.data) {
			t.Fatalf("fast subscriber lost event %d: %#v", i, got)
		}
		if len(slow) > 32 || len(legacy) > 32 {
			t.Fatal("subscriber exceeded its bound")
		}
	}
	if first := <-slow; first.name != api.EventSyncRequired || string(first.data) != "{}" {
		t.Fatalf("slow subscriber silently lost events: %#v", first)
	}
	if first := <-legacy; first.name != api.EventPlansChanged || string(first.data) != "0" {
		t.Fatalf("legacy subscriber behavior changed: %#v", first)
	}
}

func TestEventOverflowMarkerPrecedesNewControlEvents(t *testing.T) {
	h := newHub()
	ch := h.subscribeResync(true)
	defer h.unsubscribe(ch)
	for range 33 {
		h.publish(event{api.EventScanProgress, []byte("{}")})
	}
	h.publish(event{api.EventScanDone, []byte("{}")})
	h.publish(event{api.EventHistoryChanged, []byte("{}")})
	for _, name := range []string{api.EventSyncRequired, api.EventScanDone, api.EventHistoryChanged} {
		if got := <-ch; got.name != name {
			t.Fatalf("got %s, want %s", got.name, name)
		}
	}
}

func TestConcurrentEventOverflowAndSubscriptionRetirement(t *testing.T) {
	h := newHub()
	ch := h.subscribeResync(true)
	var group sync.WaitGroup
	for range 4 {
		group.Go(func() {
			for range 1000 {
				h.publish(event{api.EventPlansChanged, []byte("{}")})
			}
		})
	}
	group.Go(func() {
		for range 1000 {
			h.unsubscribe(h.subscribeResync(true))
		}
	})
	group.Wait()
	if len(ch) > 32 {
		t.Fatal("unbounded subscriber")
	}
	h.unsubscribe(ch)
	if len(h.subs) != 0 {
		t.Fatal("retired subscriptions remain registered")
	}
}

func TestEventsSubscribeBeforeHelloAndHonorTheResyncOptIn(t *testing.T) {
	h := newHub()
	s := &Server{hub: h}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	req := httptest.NewRequest("GET", "/api/v1/events?resync=1", nil).WithContext(ctx)
	subscribed := false
	writer := &eventHelloRecorder{ResponseRecorder: httptest.NewRecorder(), firstWrite: func() {
		h.mu.Lock()
		for _, optedIn := range h.subs {
			subscribed = optedIn
		}
		h.mu.Unlock()
		cancel()
	}}
	s.handleEvents(writer, req)
	if !subscribed || len(h.subs) != 0 {
		t.Fatal("subscription was not active during hello or was not retired")
	}
}

type eventHelloRecorder struct {
	*httptest.ResponseRecorder
	firstWrite func()
}

func (r *eventHelloRecorder) Write(p []byte) (int, error) {
	if r.firstWrite != nil {
		callback := r.firstWrite
		r.firstWrite = nil
		callback()
	}
	return r.ResponseRecorder.Write(p)
}
