//go:build !ebb_desktop

package server

import (
	"context"
	"errors"
	"net"
	"os"

	"github.com/doguyilmaz/ebb/internal/server/assets"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func (o *EngineOwner) Serve(ctx context.Context, s *Server, addr string, daemon bool, ready func(string)) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	if sys.StateDir(o.env) != sys.StateDir(s.app.Env) {
		return errors.New("engine owner and server must use the same state directory")
	}
	listener, err := net.Listen("tcp", addr)
	if err != nil {
		return err
	}
	defer listener.Close()
	status := Status{PID: os.Getpid(), Port: listener.Addr().(*net.TCPAddr).Port,
		Version: s.version, Started: o.env.Now(), Daemon: daemon, Instance: o.instance, APIOnly: assets.Native}
	if err := WriteStatus(o.env, status); err != nil {
		return err
	}
	return serveListener(ctx, s, listener, ready)
}
