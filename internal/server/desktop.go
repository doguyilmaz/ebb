//go:build ebb_desktop

package server

import (
	"bytes"
	"context"
	"crypto/subtle"
	"encoding/binary"
	"encoding/json"
	"errors"
	"io"
	"net"
	"net/url"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
)

// Each connection carries one operation. Closing it cancels the operation,
// without sharing a queue with long scans or the live subscription.
type Server struct {
	app     *app.App
	version string
	hub     *hub
	token   string
	routes  []desktopRoute
}

type desktopRoute struct {
	method string
	parts  []string
	handle operation
}

func (s *Server) operation(pattern string, h operation) {
	method, path, _ := strings.Cut(pattern, " ")
	s.routes = append(s.routes, desktopRoute{method, strings.Split(path, "/"), h})
}

// All desktop routes require the owner's token, including public reads.
func (s *Server) private(pattern string, h operation) { s.operation(pattern, h) }

func (s *Server) dispatch(ctx context.Context, method string, u *url.URL, body []byte) (any, error) {
	parts := strings.Split(u.EscapedPath(), "/")
	for i, raw := range parts {
		part, err := url.PathUnescape(raw)
		if err != nil || part == "." || part == ".." || strings.ContainsAny(part, "/\x00") || i > 0 && part == "" {
			return nil, badRequest("invalid path")
		}
		parts[i] = part
	}
routes:
	for _, route := range s.routes {
		if method != route.method || len(parts) != len(route.parts) {
			continue
		}
		var args map[string]string
		for i, part := range route.parts {
			if strings.HasPrefix(part, "{") {
				if args == nil {
					args = make(map[string]string)
				}
				args[part[1:len(part)-1]] = parts[i]
			} else if parts[i] != part {
				continue routes
			}
		}
		return route.handle(&request{
			ctx: ctx, query: u.Query(), value: func(k string) string { return args[k] },
			local: true, length: int64(len(body)), body: bytes.NewReader(body),
		})
	}
	return nil, coded(statusNotFound, "", "no such endpoint")
}

func newDesktop(a *app.App, version, token string) *Server {
	s := &Server{app: a, version: version, hub: newHub(), token: token}
	s.observeReloads()
	s.operation("GET /api/v1/health", func(*request) (any, error) {
		return api.Health{OK: true, Allowed: true, Version: version, Capabilities: engineCapabilities()}, nil
	})
	s.private("GET /api/v1/daemon", func(*request) (any, error) { return api.Daemon{Supported: false}, nil })
	s.private("GET /api/v1/scans/preview", func(r *request) (any, error) {
		filter := r.query.Get("q")
		if len(filter) > 1024 || len(r.query["q"]) > 1 {
			return nil, badRequest("invalid folder filter")
		}
		fields := len(r.query) - len(r.query["q"])
		if fields == 0 {
			return s.app.ScanPreview(r.ctx, 0, 0, filter), nil
		}
		epoch, err := strconv.ParseUint(r.query.Get("epoch"), 10, 64)
		folder, folderErr := strconv.ParseUint(r.query.Get("folder"), 10, 32)
		if err != nil || epoch == 0 || folderErr != nil || fields != 2 || len(r.query["epoch"]) != 1 || len(r.query["folder"]) != 1 {
			return nil, badRequest("invalid preview folder")
		}
		return s.app.ScanPreview(r.ctx, epoch, tree.ID(folder), filter), nil
	})
	s.dataRoutes()
	s.cleanRoutes()
	s.dupesRoutes()
	return s
}

func (o *EngineOwner) RunDesktop(parent context.Context, a *app.App, version string, ready func()) error {
	ctx, cancel := context.WithCancel(parent)
	var workers sync.WaitGroup
	defer func() {
		cancel()
		<-a.BeginShutdown()
		workers.Wait()
	}()
	if err := parent.Err(); err != nil {
		return err
	}
	if sys.StateDir(o.env) != sys.StateDir(a.Env) {
		return errors.New("engine owner and app must use the same state directory")
	}
	dir := "/tmp/ebb-" + o.instance
	if err := os.Mkdir(dir, 0700); err != nil {
		return err
	}
	defer os.Remove(dir)
	ln, err := net.ListenUnix("unix", &net.UnixAddr{Name: dir + "/engine", Net: "unix"})
	if err != nil {
		return err
	}
	defer ln.Close()
	s := newDesktop(a, version, o.token)
	record := Status{PID: os.Getpid(), Version: version, Started: o.env.Now(), Instance: o.instance, Desktop: true}
	if err := WriteStatus(o.env, record); err != nil {
		return err
	}
	workers.Go(func() { a.Watch(ctx) })
	context.AfterFunc(ctx, func() { ln.Close() })
	ready()
	slots := make(chan struct{}, 64)
	for {
		conn, err := ln.AcceptUnix()
		if err != nil {
			if ctx.Err() != nil {
				return nil
			}
			return err
		}
		select {
		case slots <- struct{}{}:
			workers.Go(func() { defer func() { <-slots }(); s.handle(ctx, conn) })
		default:
			conn.Close()
		}
	}
}

func (s *Server) handle(parent context.Context, conn net.Conn) {
	defer conn.Close()
	ctx, cancel := context.WithCancel(parent)
	defer cancel()
	stop := context.AfterFunc(parent, func() { conn.Close() })
	defer stop()
	conn.SetReadDeadline(time.Now().Add(5 * time.Second))
	var header [8]byte
	if _, err := io.ReadFull(conn, header[:]); err != nil || string(header[:4]) != "EBB1" {
		return
	}
	n := binary.LittleEndian.Uint32(header[4:])
	if n > 2<<20 {
		return
	}
	frame := make([]byte, n)
	if _, err := io.ReadFull(conn, frame); err != nil {
		return
	}
	token, rest, ok := bytes.Cut(frame, []byte{'\n'})
	if !ok || s.token == "" || subtle.ConstantTimeCompare(token, []byte(s.token)) != 1 {
		return
	}
	line, body, ok := bytes.Cut(rest, []byte{'\n'})
	if !ok || len(body) > 1<<20 {
		return
	}
	method, path, ok := strings.Cut(string(line), " ")
	u, err := url.ParseRequestURI(path)
	if !ok || err != nil || u.IsAbs() || u.Host != "" {
		return
	}
	conn.SetReadDeadline(time.Time{})
	go func() {
		var b [1]byte
		_, _ = conn.Read(b[:])
		cancel()
	}()
	if method == "GET" && u.Path == "/api/v1/events" {
		s.events(ctx, conn)
		return
	}
	v, err := s.dispatch(ctx, method, u, body)
	status := 200
	if err != nil {
		status, v = failureResponse(v, err)
	} else if a, ok := v.(accepted); ok {
		status, v = 202, a.v
	} else if v == nil {
		sendFrame(conn, 204, 0, nil)
		return
	}
	if status == 200 {
		if kind, b := packList(v); kind != 0 {
			sendFrame(conn, status, kind, b)
			return
		}
	}
	b, err := json.Marshal(v)
	if err != nil {
		sendFrame(conn, 500, 0, nil)
		return
	}
	sendFrame(conn, status, 0, b)
}

func sendFrame(conn net.Conn, status int, kind uint16, b []byte) error {
	if len(b) > 256<<20 {
		return errors.New("reply too large")
	}
	var h [8]byte
	binary.LittleEndian.PutUint32(h[:], uint32(len(b)))
	binary.LittleEndian.PutUint16(h[4:], uint16(status))
	binary.LittleEndian.PutUint16(h[6:], kind)
	conn.SetWriteDeadline(time.Now().Add(30 * time.Second))
	buffers := net.Buffers{h[:], b}
	_, err := buffers.WriteTo(conn)
	return err
}

func (s *Server) events(ctx context.Context, c net.Conn) {
	ch := s.hub.subscribeResync(true)
	defer s.hub.unsubscribe(ch)
	if sendFrame(c, 200, 0, []byte(api.EventHello+"\n{}")) != nil {
		return
	}
	tick := time.NewTicker(25 * time.Second)
	defer tick.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case e := <-ch:
			if sendFrame(c, 200, 0, append([]byte(e.name+"\n"), e.data...)) != nil {
				return
			}
		case <-tick.C:
			if sendFrame(c, 200, 0, nil) != nil {
				return
			}
		}
	}
}

const supportsScanPreview = true
const supportsHandoff = false
