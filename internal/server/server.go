// Package server serves the local web app: a token-protected JSON API on the
// loopback interface plus the embedded single-page frontend.
package server

import (
	"context"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/server/assets"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

type Server struct {
	app           *app.App
	token         string
	version       string
	hub           *hub
	mux           *http.ServeMux
	spa           http.Handler
	tickets       tickets
	stopRequested chan struct{}
	stopOnce      sync.Once
}

func New(a *app.App, version, token string) *Server {
	s := &Server{app: a, token: token, version: version, hub: newHub(), mux: http.NewServeMux(), spa: assets.Handler("/api/"), stopRequested: make(chan struct{})}
	a.SetExternalReloadHandler(func(r *app.ScanResult) {
		s.Notify(api.EventScanDone, r.Meta)
		s.Notify(api.EventFindingsChanged, nil)
		s.Notify(api.EventHistoryChanged, nil)
	})
	a.SetExternalDuplicatesReloadHandler(func() {
		s.Notify(api.EventDupesDone, map[string]any{"error": ""})
	})
	s.routes()
	return s
}

func (s *Server) Token() string { return s.token }

// loopbackHost refuses requests whose Host is not this machine: a page on a
// rebound DNS name reaches 127.0.0.1 but still sends its own name.
func loopbackHost(host string) bool {
	if h, _, err := net.SplitHostPort(host); err == nil {
		host = h
	}
	return host == "127.0.0.1" || host == "localhost" || host == "::1"
}

func (s *Server) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	if !loopbackHost(r.Host) {
		writeJSON(w, http.StatusMisdirectedRequest, map[string]string{"error": "host not allowed"})
		return
	}
	if s.cors(w, r) {
		return
	}
	s.mux.ServeHTTP(w, r)
}

func (s *Server) api(pattern string, h func(http.ResponseWriter, *http.Request) (any, error)) {
	s.mux.HandleFunc(pattern, s.auth(s.json(h)))
}

// local registers a route only this machine's own token may call: a token
// issued to a paired page must never widen web access for itself or others.
func (s *Server) local(pattern string, h func(http.ResponseWriter, *http.Request) (any, error)) {
	s.mux.HandleFunc(pattern, s.auth(func(w http.ResponseWriter, r *http.Request) {
		if !s.master(r) {
			writeJSON(w, http.StatusForbidden, map[string]string{"error": "only ebb on this machine can manage web access", "code": "local-only"})
			return
		}
		s.json(h)(w, r)
	}))
}

func (s *Server) routes() {
	s.mux.HandleFunc("GET "+healthPath, s.json(s.health))
	s.mux.HandleFunc("POST /api/v1/pair", s.json(s.pair))
	s.local("GET /api/v1/web", s.webAccess)
	s.local("POST /api/v1/web/allow", s.webAllow)
	s.local("POST /api/v1/web/deny", s.webDeny)
	s.api("POST /api/v1/events/ticket", s.eventTicket)
	s.mux.HandleFunc("GET /api/v1/events", s.streamAuth(s.handleEvents))
	s.dataRoutes()
	s.cleanRoutes()
	s.daemonRoutes()
	s.dupesRoutes()
	s.handoffRoutes()
	s.mux.HandleFunc("/api/", s.auth(func(w http.ResponseWriter, r *http.Request) {
		// The hosted window matches this exact text to tell an older ebb from a missing item: keep it.
		writeJSON(w, http.StatusNotFound, map[string]string{"error": "no such endpoint"})
	}))
	s.mux.Handle("/", s.spa)
}

// bearer reads the token from the header only: a token in a URL ends up in
// histories and logs. The event stream, which a browser opens without
// headers, uses a ticket instead (see events.go).
func bearer(r *http.Request) string {
	tok, _ := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
	return tok
}

func (s *Server) master(r *http.Request) bool {
	return subtle.ConstantTimeCompare([]byte(bearer(r)), []byte(s.token)) == 1
}

func (s *Server) authorized(r *http.Request) bool { return s.valid(bearer(r)) }

func (s *Server) valid(tok string) bool {
	return tok != "" && (subtle.ConstantTimeCompare([]byte(tok), []byte(s.token)) == 1 || s.app.WebTokenValid(tok))
}

func (s *Server) auth(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if !s.authorized(r) {
			writeJSON(w, http.StatusUnauthorized, map[string]string{"error": "unauthorized"})
			return
		}
		next(w, r)
	}
}

type httpError struct {
	status int
	code   string
	msg    string
}

func (e *httpError) Error() string { return e.msg }

func badRequest(msg string) error              { return &httpError{http.StatusBadRequest, "", msg} }
func coded(status int, code, msg string) error { return &httpError{status, code, msg} }

func (s *Server) json(h func(http.ResponseWriter, *http.Request) (any, error)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		v, err := h(w, r)
		if err != nil {
			status, code := http.StatusInternalServerError, ""
			var he *httpError
			switch {
			case errors.As(err, &he):
				status, code = he.status, he.code
			case errors.Is(err, app.ErrNeverScanned):
				status, code = http.StatusConflict, "never-scanned"
			case errors.Is(err, app.ErrScanRunning):
				status, code = http.StatusConflict, "scan-running"
			case errors.Is(err, app.ErrCleaning):
				status, code = http.StatusConflict, "cleaning"
			case errors.Is(err, app.ErrSearching):
				status, code = http.StatusConflict, "searching"
			case errors.Is(err, app.ErrShuttingDown):
				status, code = http.StatusServiceUnavailable, "engine-stopping"
			case errors.Is(err, app.ErrWorkBusy):
				status, code = http.StatusConflict, "operation-busy"
			case errors.Is(err, app.ErrHandoffPreparing):
				status, code = http.StatusConflict, "engine-handoff"
			case errors.Is(err, app.ErrPendingReviews):
				status, code = http.StatusConflict, "pending-reviews"
			case errors.Is(err, app.ErrHandoffTicket):
				status, code = http.StatusGone, "handoff-expired"
			}
			body := map[string]string{"error": err.Error()}
			if code != "" {
				body["code"] = code
			}
			writeJSON(w, status, body)
			return
		}
		if v == nil {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		if _, ok := v.(handoffStopReply); ok {
			writeJSON(w, http.StatusAccepted, map[string]bool{"stopping": true})
			if flusher, ok := w.(http.Flusher); ok {
				flusher.Flush()
			}
			s.stopOnce.Do(func() { close(s.stopRequested) })
			return
		}
		if a, ok := v.(accepted); ok {
			writeJSON(w, http.StatusAccepted, a.v)
			return
		}
		writeJSON(w, http.StatusOK, v)
	}
}

// accepted answers 202: the work goes on after the reply.
type accepted struct{ v any }

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	enc := json.NewEncoder(w)
	_ = enc.Encode(v)
}

func decode(r *http.Request, v any) error {
	if err := json.NewDecoder(http.MaxBytesReader(nil, r.Body, 1<<20)).Decode(v); err != nil {
		return badRequest("invalid JSON body: " + err.Error())
	}
	return nil
}

// LoadOrCreateToken keeps one API token per machine in the state folder, so
// a restarted server keeps working for an open page.
func LoadOrCreateToken(env sys.Env) (string, error) {
	p := filepath.Join(sys.StateDir(env), "ui-token")
	if b, err := os.ReadFile(p); err == nil && len(strings.TrimSpace(string(b))) >= 32 {
		return strings.TrimSpace(string(b)), nil
	}
	tok := state.NewToken()
	return tok, state.WriteAtomic(p, []byte(tok+"\n"), 0o600)
}

// Serve listens on addr (loopback) until ctx ends.
func Serve(ctx context.Context, s *Server, addr string, ready func(url string)) error {
	ln, err := net.Listen("tcp", addr)
	if err != nil {
		return err
	}
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	srv := &http.Server{Handler: s, ReadHeaderTimeout: 10 * time.Second,
		BaseContext: func(net.Listener) context.Context { return ctx }}
	if ready != nil {
		ready("http://" + ln.Addr().String() + "/#token=" + s.token)
	}
	served, stopped := make(chan struct{}), make(chan struct{})
	go func() {
		defer close(stopped)
		select {
		case <-ctx.Done():
		case <-served:
		case <-s.stopRequested:
		}
		// Close admission before waiting. HTTP handlers finish their current
		// item; admitted background tasks and completion callbacks also drain.
		cancel()
		drained := s.app.BeginShutdown()
		_ = srv.Shutdown(context.Background())
		<-drained
	}()
	err = srv.Serve(ln)
	close(served)
	<-stopped
	if err != nil && !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	return nil
}
