package server

import (
	"context"
	"errors"
	"net"
	"os"
	"path/filepath"
	"sync"

	"github.com/doguyilmaz/ebb/internal/server/assets"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

var ErrEngineOwned = errors.New("another ebb engine is starting or serving this state directory")

// EngineOwner owns bootstrap, discovery and the entire serving lifetime.
// Its lifecycle owner closes it only after serving, operations and watchers
// have returned. Token is immutable after OpenEngine returns.
type EngineOwner struct {
	env      sys.Env
	lease    *state.Lease
	token    string
	instance string
	once     sync.Once
	err      error
}

func claimEngine(env sys.Env) (*EngineOwner, error) {
	lease, err := state.TryLease(filepath.Join(sys.StateDir(env), "engine.lock"))
	if errors.Is(err, state.ErrLeaseBusy) {
		return nil, ErrEngineOwned
	}
	if err != nil {
		return nil, err
	}
	// Legacy engines do not own engine.lock. A live discovery record still
	// prevents a new engine from taking their state; never signal them here.
	if _, live := Live(env); live {
		lease.Close()
		return nil, ErrEngineOwned
	}
	return &EngineOwner{env: env, lease: lease, instance: state.NewToken()}, nil
}

func OpenEngine(env sys.Env) (*EngineOwner, error) {
	owner, err := claimEngine(env)
	if err != nil {
		return nil, err
	}
	owner.token, err = loadOrCreateOwnedToken(env)
	if err != nil {
		owner.Close()
		return nil, err
	}
	return owner, nil
}

func (o *EngineOwner) Token() string { return o.token }

// Close removes only this instance's discovery record while ownership is
// still held. A failed/losing startup cannot erase another owner's record.
func (o *EngineOwner) Close() error {
	o.once.Do(func() {
		var current Status
		if err := state.LoadJSON(statusPath(o.env), &current); err == nil {
			if current.Instance == o.instance {
				o.err = os.Remove(statusPath(o.env))
			}
		} else if !state.IsNotExist(err) {
			o.err = err
		}
		o.err = errors.Join(o.err, o.lease.Close())
	})
	return o.err
}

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
