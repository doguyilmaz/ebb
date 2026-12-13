package server

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/url"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
)

const (
	statusBadRequest          = 400
	statusForbidden           = 403
	statusNotFound            = 404
	statusConflict            = 409
	statusGone                = 410
	statusInternalServerError = 500
	statusServiceUnavailable  = 503
)

type operation func(*request) (any, error)

type request struct {
	ctx    context.Context
	query  url.Values
	value  func(string) string
	local  bool
	length int64
	body   io.Reader
}

func decode(r *request, v any) error {
	if err := json.NewDecoder(r.body).Decode(v); err != nil {
		return badRequest("invalid JSON body: " + err.Error())
	}
	return nil
}

func (s *Server) observeReloads() {
	a := s.app
	a.SetExternalReloadHandler(func(r *app.ScanResult) {
		s.Notify(api.EventScanDone, r.Meta)
		s.Notify(api.EventFindingsChanged, nil)
		s.Notify(api.EventHistoryChanged, nil)
	})
	a.SetExternalDuplicatesReloadHandler(func() {
		s.Notify(api.EventDupesDone, map[string]any{"error": ""})
	})
}

// accepted answers 202: the work goes on after the reply.
type accepted struct{ v any }

type httpError struct {
	status int
	code   string
	msg    string
}

func (e *httpError) Error() string { return e.msg }

func badRequest(msg string) error              { return &httpError{statusBadRequest, "", msg} }
func coded(status int, code, msg string) error { return &httpError{status, code, msg} }

func failureResponse(v any, err error) (int, any) {
	status, code := statusInternalServerError, ""
	var he *httpError
	switch {
	case errors.As(err, &he):
		status, code = he.status, he.code
	case errors.Is(err, app.ErrNeverScanned):
		status, code = statusConflict, "never-scanned"
	case errors.Is(err, app.ErrScanRunning):
		status, code = statusConflict, "scan-running"
	case errors.Is(err, app.ErrCleaning):
		status, code = statusConflict, "cleaning"
	case errors.Is(err, app.ErrSearching):
		status, code = statusConflict, "searching"
	case errors.Is(err, app.ErrShuttingDown):
		status, code = statusServiceUnavailable, "engine-stopping"
	case errors.Is(err, app.ErrWorkBusy):
		status, code = statusConflict, "operation-busy"
	case errors.Is(err, app.ErrHandoffPreparing):
		status, code = statusConflict, "engine-handoff"
	case errors.Is(err, app.ErrServiceChanging):
		status, code = statusConflict, "engine-updating"
	case errors.Is(err, app.ErrPendingReviews):
		status, code = statusConflict, "pending-reviews"
	case errors.Is(err, app.ErrHandoffTicket):
		status, code = statusGone, "handoff-expired"
	}
	body := map[string]string{"error": err.Error()}
	if code != "" {
		body["code"] = code
	}

	switch v.(type) {
	case api.PlanExecutionFailure, api.RestoreFailure:
		return status, v
	}
	return status, body
}
