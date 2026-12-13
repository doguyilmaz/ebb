//go:build !ebb_desktop

package server

import "net/http"

type handoffStopReply struct{}

func (s *Server) handoffRoutes() {
	s.local("POST /api/v1/engine/handoff/prepare", func(http.ResponseWriter, *http.Request) (any, error) {
		return s.app.PrepareHandoff()
	})
	s.local("POST /api/v1/engine/handoff/abort", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		ticket, err := handoffRequest(r)
		if err != nil {
			return nil, err
		}
		return nil, s.app.AbortHandoff(ticket)
	})
	s.local("POST /api/v1/engine/handoff/commit", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		ticket, err := handoffRequest(r)
		if err != nil {
			return nil, err
		}
		if err := s.app.CommitHandoff(ticket); err != nil {
			return nil, err
		}
		return handoffStopReply{}, nil
	})
}

func handoffRequest(r *http.Request) (string, error) {
	var request struct {
		Ticket string `json:"ticket"`
	}
	if err := decodeHTTP(r, &request); err != nil {
		return "", err
	}
	if request.Ticket == "" {
		return "", badRequest("a handoff ticket is required")
	}
	return request.Ticket, nil
}
