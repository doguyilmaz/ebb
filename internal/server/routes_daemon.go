//go:build !ebb_desktop

package server

import (
	"context"
	"errors"
	"net/http"

	"github.com/doguyilmaz/ebb/internal/svc"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func (s *Server) daemonRoutes() {
	s.api("GET /api/v1/daemon", func(http.ResponseWriter, *http.Request) (any, error) { return svc.Local(s.app.Env).Read(), nil })
	s.local("GET /api/v1/daemon/change", func(http.ResponseWriter, *http.Request) (any, error) { return svc.Local(s.app.Env).ChangeStatus(), nil })
	s.local("POST /api/v1/daemon/install", s.daemonAct("install", svc.Service.Install))
	s.local("POST /api/v1/daemon/restart", s.daemonAct("restart", svc.Service.Restart))
	s.local("POST /api/v1/daemon/uninstall", s.daemonAct("uninstall", svc.Service.Uninstall))
	s.local("POST /api/v1/daemon/recover", s.daemonAct("recover", svc.Service.Recover))
}

func (s *Server) daemonAct(action string, act func(svc.Service, context.Context) (string, error)) func(http.ResponseWriter, *http.Request) (any, error) {
	return func(_ http.ResponseWriter, r *http.Request) (any, error) {
		sv := svc.Local(s.app.Env)
		if !sys.Sandboxed(s.app.Env) {
			change, err := sv.StartChange(action)
			if err != nil {
				if errors.Is(err, svc.ErrChangeBusy) {
					return nil, coded(http.StatusConflict, "engine-updating", err.Error())
				}
				return nil, badRequest(err.Error())
			}
			st := sv.Read()
			st.Change = &change
			return accepted{st}, nil
		}
		if _, err := act(sv, r.Context()); err != nil {
			if errors.Is(err, svc.ErrUnsupported) {
				return nil, coded(http.StatusConflict, "unsupported", err.Error())
			}
			return nil, badRequest(err.Error())
		}
		return sv.Read(), nil
	}
}
