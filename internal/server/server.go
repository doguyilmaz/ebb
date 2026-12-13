//go:build !ebb_desktop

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
	"strings"
	"sync"
	"time"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/server/assets"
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
	s.observeReloads()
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
			writeJSON(w, http.StatusForbidden, map[string]string{"error": "this action requires ebb on this machine", "code": "local-only"})
			return
		}
		s.json(h)(w, r)
	}))
}

func (s *Server) routes() {
	s.mux.HandleFunc("GET "+healthPath, s.json(s.health))
	s.mux.HandleFunc("POST /api/v1/pair", s.json(s.pair))
	s.local("POST /api/v1/web/allow", s.webAllow)
	s.api("POST /api/v1/events/ticket", s.eventTicket)
	s.mux.HandleFunc("GET /api/v1/events", s.streamAuth(s.handleEvents))
	s.mux.HandleFunc("GET /api/v1/report", s.auth(s.report))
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

func (s *Server) json(h func(http.ResponseWriter, *http.Request) (any, error)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		v, err := h(w, r)
		if err != nil {
			status, body := failureResponse(v, err)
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

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	enc := json.NewEncoder(w)
	_ = enc.Encode(v)
}

func decodeHTTP(r *http.Request, v any) error {
	if err := json.NewDecoder(http.MaxBytesReader(nil, r.Body, 1<<20)).Decode(v); err != nil {
		return badRequest("invalid JSON body: " + err.Error())
	}
	return nil
}

// Serve listens on addr (loopback) until ctx ends.
func Serve(ctx context.Context, s *Server, addr string, ready func(url string)) error {
	owner, err := claimEngine(s.app.Env)
	if err != nil {
		return err
	}
	defer owner.Close()
	return owner.Serve(ctx, s, addr, false, ready)
}

func serveListener(ctx context.Context, s *Server, ln net.Listener, ready func(url string)) error {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	srv := &http.Server{Handler: s, ReadHeaderTimeout: 10 * time.Second,
		BaseContext: func(net.Listener) context.Context { return ctx }}
	if ready != nil {
		url := "http://" + ln.Addr().String()
		if !assets.Native {
			url += "/#token=" + s.token
		}
		ready(url)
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
	err := srv.Serve(ln)
	close(served)
	<-stopped
	if err != nil && !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	return nil
}

func (s *Server) operation(pattern string, h operation) { s.api(pattern, s.adapt(h)) }
func (s *Server) private(pattern string, h operation)   { s.local(pattern, s.adapt(h)) }
func (s *Server) adapt(h operation) func(http.ResponseWriter, *http.Request) (any, error) {
	return func(_ http.ResponseWriter, r *http.Request) (any, error) {
		return h(&request{ctx: r.Context(), query: r.URL.Query(), value: r.PathValue, local: s.master(r), length: r.ContentLength, body: http.MaxBytesReader(nil, r.Body, 1<<20)})
	}
}

const supportsScanPreview = false
const supportsHandoff = true
