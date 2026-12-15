package server

import (
	"encoding/json"
	"sync"

	"github.com/doguyilmaz/ebb/internal/api"
)

type event struct {
	name string
	data []byte
}

// hub fans out events without letting one slow subscriber stall the others.
// Opted-in subscribers receive an explicit resync marker after an overflow.
type hub struct {
	mu   sync.Mutex
	subs map[chan event]bool
}

func newHub() *hub { return &hub{subs: map[chan event]bool{}} }

func (h *hub) subscribe() chan event {
	return h.subscribeResync(false)
}

func (h *hub) subscribeResync(resync bool) chan event {
	ch := make(chan event, 32)
	h.mu.Lock()
	h.subs[ch] = resync
	h.mu.Unlock()
	return ch
}

func (h *hub) unsubscribe(ch chan event) {
	h.mu.Lock()
	delete(h.subs, ch)
	h.mu.Unlock()
}

func (h *hub) publish(e event) {
	h.mu.Lock()
	defer h.mu.Unlock()
	for ch, resync := range h.subs {
		select {
		case ch <- e:
		default:
			if resync {
				// Discard stale deltas as one bounded unit. This marker remains
				// queued even when a later overflow requires another replacement.
			drain:
				for {
					select {
					case <-ch:
					default:
						break drain
					}
				}
				ch <- event{api.EventSyncRequired, []byte("{}")}
			}
		}
	}
}

// Notify sends an event (one of the api.Event* names) to every open page.
func (s *Server) Notify(name string, data any) {
	b, err := json.Marshal(data)
	if err != nil || data == nil {
		b = []byte("{}")
	}
	s.hub.publish(event{name, b})
}
