package server

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"os"
	"slices"
	"strconv"
	"sync"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/history"
	"github.com/doguyilmaz/ebb/internal/report"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func (s *Server) dataRoutes() {
	s.appInspectionRoutes()
	s.appPresenceRoutes()
	s.api("GET /api/v1/status", s.status)
	s.api("POST /api/v1/scans", s.startScan)
	s.api("GET /api/v1/scans/current", func(http.ResponseWriter, *http.Request) (any, error) { return s.app.ScanState(), nil })
	s.api("DELETE /api/v1/scans/current", func(http.ResponseWriter, *http.Request) (any, error) {
		if !s.app.StopScan() {
			return nil, coded(http.StatusConflict, "no-scan", "no scan is running")
		}
		return accepted{s.app.ScanState()}, nil
	})
	s.api("GET /api/v1/volumes", func(http.ResponseWriter, *http.Request) (any, error) { return volume.Disks(), nil })
	s.local("GET /api/v1/storage/locations", s.storageLocations)
	s.local("GET /api/v1/storage/disks", s.storageDisks)
	s.local("POST /api/v1/storage/selection", s.storageSelection)
	s.local("POST /api/v1/storage/scans", s.startBoundScan)
	s.api("GET /api/v1/sources", func(http.ResponseWriter, *http.Request) (any, error) { return s.app.Sources() })
	s.api("GET /api/v1/packages", func(http.ResponseWriter, *http.Request) (any, error) { return s.app.Packages() })
	s.api("GET /api/v1/apps", func(_ http.ResponseWriter, r *http.Request) (any, error) { return s.app.Apps(r.Context()) })
	s.api("GET /api/v1/volume", func(http.ResponseWriter, *http.Request) (any, error) { return s.app.Volume() })
	s.api("GET /api/v1/volume/current", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		value, err := s.app.CurrentCapacity(r.Context(), r.URL.Query().Get("scan"))
		if errors.Is(err, app.ErrCapacityScanChanged) {
			return nil, coded(http.StatusConflict, "scan-changed", err.Error())
		}
		if errors.Is(err, volume.ErrCurrentUnavailable) {
			return nil, coded(http.StatusConflict, "volume-unavailable", err.Error())
		}
		return value, err
	})
	s.api("GET /api/v1/tree", s.tree)
	s.api("GET /api/v1/ages", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		out, err := s.app.Ages(r.URL.Query().Get("path"))
		return out, pathError(err)
	})
	s.api("GET /api/v1/children", s.children)
	s.api("GET /api/v1/directory", s.directory)
	s.api("GET /api/v1/explain", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		out, err := s.app.ExplainContext(r.Context(), r.URL.Query().Get("path"))
		return out, pathError(err)
	})
	s.api("GET /api/v1/files", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		q := r.URL.Query()
		min, _ := strconv.ParseUint(q.Get("minSize"), 10, 64)
		out, err := s.app.FilesContext(r.Context(), q.Get("path"), max(min, 1<<20), intParam(r, "olderThanDays", 0, 0, 36500), intParam(r, "limit", 200, 1, 5000))
		return out, pathError(err)
	})
	s.api("GET /api/v1/search", s.search)
	s.api("GET /api/v1/findings", s.findings)
	s.mux.HandleFunc("GET /api/v1/report", s.auth(s.report))
	s.api("POST /api/v1/reveal", s.reveal)
	s.api("POST /api/v1/ask", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		var req api.AskRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		out, err := s.app.Ask(r.Context(), req)
		if errors.Is(err, app.ErrAskUnavailable) {
			return nil, coded(http.StatusConflict, "ask-unavailable", err.Error())
		}
		return out, pathError(err)
	})
	s.api("POST /api/v1/choose-folder", func(_ http.ResponseWriter, r *http.Request) (any, error) {
		var req api.ChooseRequest
		if err := decode(r, &req); err != nil {
			return nil, err
		}
		ctx, cancel := context.WithTimeout(r.Context(), 5*time.Minute)
		defer cancel()
		path, err := s.app.ChooseFolder(ctx, req.Purpose)
		if errors.Is(err, sys.ErrSandbox) {
			return nil, coded(http.StatusConflict, "sandboxed", "the folder chooser is off in the sandbox; type the path instead")
		}
		if errors.Is(err, app.ErrBadChoosePurpose) {
			return nil, badRequest(err.Error())
		}
		if err != nil {
			return nil, err
		}
		return api.ChooseResponse{Path: path}, nil
	})
	s.api("GET /api/v1/history", s.history)
	s.api("GET /api/v1/history/diff", s.diff)
	s.api("GET /api/v1/settings", func(http.ResponseWriter, *http.Request) (any, error) { return s.app.Settings(), nil })
	s.api("POST /api/v1/settings", s.saveSettings)
	s.local("POST /api/v1/settings/compare", s.compareSettings)
}

// pathError maps the facade's path errors to HTTP.
func pathError(err error) error {
	switch {
	case errors.Is(err, walk.ErrScanRootChanged):
		return coded(http.StatusConflict, "scan-location-changed", err.Error())
	case errors.Is(err, app.ErrOutsideRoot):
		return coded(http.StatusBadRequest, "outside-root", err.Error())
	case errors.Is(err, app.ErrNotInScan):
		return coded(http.StatusNotFound, "not-found", err.Error())
	}
	return err
}

func intParam(r *http.Request, name string, def, lo, hi int) int {
	v, err := strconv.Atoi(r.URL.Query().Get(name))
	if err != nil {
		return def
	}
	return max(lo, min(hi, v))
}

func (s *Server) status(_ http.ResponseWriter, r *http.Request) (any, error) {
	status := s.app.Status(s.version)
	if r.URL.Query().Get("connection") == "1" {
		activity := s.app.DuplicateActivity()
		status.Connection = &api.ConnectionSnapshot{Capabilities: engineCapabilities(), Duplicates: api.DuplicateActivity{
			Running: activity.Running, Stopped: activity.Stopped, Progress: activity.Progress, Error: activity.Error,
		}}
		return status, nil
	}
	// The status poll is already the page's cross-process heartbeat. Let the
	// duplicate cache use that heartbeat too, so a terminal search can refresh
	// an open duplicates page without a second polling loop.
	s.app.RefreshExternalDuplicates()
	return status, nil
}

func (s *Server) startScan(_ http.ResponseWriter, r *http.Request) (any, error) {
	return s.startScanRequest(r, false)
}

// A distinct endpoint prevents an older engine from ignoring an unknown
// identity field and silently starting an unbound scan after a service swap.
func (s *Server) startBoundScan(_ http.ResponseWriter, r *http.Request) (any, error) {
	return s.startScanRequest(r, true)
}

func (s *Server) startScanRequest(r *http.Request, requireIdentity bool) (any, error) {
	var req api.ScanRequest
	if r.ContentLength != 0 {
		if err := decode(r, &req); err != nil {
			return nil, err
		}
	}
	if requireIdentity && req.ExpectedRootIdentity == "" {
		return nil, badRequest("a bound scan requires the selected root identity")
	}
	if req.ExpectedRootIdentity != "" && (req.Root == "" || len(req.ExpectedRootIdentity) > 160) {
		return nil, badRequest("a bound scan needs an explicit root and a bounded identity")
	}
	if err := s.StartScan(app.ScanOptions{Root: req.Root, Threads: req.Threads, Gentle: req.Gentle, Full: req.Full, ExpectedRootIdentity: req.ExpectedRootIdentity}, nil); err != nil {
		return nil, err
	}
	return accepted{s.app.ScanState()}, nil
}

// StartScan runs a scan in the background and tells every open window how it
// goes, for a click in the window and for the background service alike.
// done, unless nil, is called once the scan ended, with its error.
func (s *Server) StartScan(opt app.ScanOptions, done func(error)) error {
	var mu sync.Mutex
	var last time.Time
	return s.app.StartScan(opt,
		func(p api.Progress) {
			mu.Lock()
			defer mu.Unlock()
			if time.Since(last) >= 250*time.Millisecond {
				last = time.Now()
				s.Notify(api.EventScanProgress, p)
			}
		},
		func(res *app.ScanResult, err error) {
			if done != nil {
				defer done(err)
			}
			if err != nil {
				s.Notify(api.EventScanDone, map[string]any{"error": err.Error(), "stopped": errors.Is(err, app.ErrScanStopped)})
				return
			}
			s.Notify(api.EventScanDone, res.Meta)
			s.Notify(api.EventFindingsChanged, nil)
			s.Notify(api.EventHistoryChanged, nil)
		})
}

func (s *Server) tree(_ http.ResponseWriter, r *http.Request) (any, error) {
	q := r.URL.Query()
	share, err := strconv.ParseFloat(q.Get("minShare"), 64)
	if err != nil || share < 0 || share > 1 {
		share = 0.005
	}
	out, err := s.app.Slice(q.Get("path"), intParam(r, "depth", 3, 1, 8), share, intParam(r, "maxNodes", 2000, 10, 20000))
	return out, pathError(err)
}

func (s *Server) children(_ http.ResponseWriter, r *http.Request) (any, error) {
	small := r.URL.Query().Get("small") == "1"
	out, err := s.app.ChildrenContext(r.Context(), r.URL.Query().Get("path"), intParam(r, "limit", 500, 1, 5000), small)
	if small {
		return out, liveDirectoryError(err)
	}
	return out, pathError(err)
}

func (s *Server) directory(_ http.ResponseWriter, r *http.Request) (any, error) {
	out, err := s.app.Directory(r.Context(), r.URL.Query().Get("path"), r.URL.Query().Get("q"), intParam(r, "limit", 2000, 1, 5000))
	return out, liveDirectoryError(err)
}

func liveDirectoryError(err error) error {
	if errors.Is(err, os.ErrNotExist) || errors.Is(err, walk.ErrStorageMetadataUnavailable) {
		return coded(http.StatusConflict, "scan-location-unavailable", "This folder cannot be read right now. Check that it is available locally and try again.")
	}
	return pathError(err)
}

func (s *Server) search(_ http.ResponseWriter, r *http.Request) (any, error) {
	q := r.URL.Query().Get("q")
	if q == "" {
		return api.SearchResponse{Items: []api.Item{}}, nil
	}
	return s.app.Search(r.Context(), q, intParam(r, "limit", 50, 1, 1000))
}

func (s *Server) findings(_ http.ResponseWriter, r *http.Request) (any, error) {
	min, _ := strconv.ParseUint(r.URL.Query().Get("minBytes"), 10, 64)
	out, err := s.app.Findings(r.URL.Query().Get("category"), min, r.URL.Query().Get("ignored") == "1")
	if err != nil {
		return nil, err
	}
	out.Notes = report.Notes(s.app, s.version)
	return out, nil
}

func (s *Server) report(w http.ResponseWriter, r *http.Request) {
	last, err := s.app.Last()
	if err != nil {
		s.json(func(http.ResponseWriter, *http.Request) (any, error) { return nil, err })(w, r)
		return
	}
	rep := report.Build(s.app.View(last), s.app.Links, s.version)
	format := r.URL.Query().Get("format")
	types := map[string]string{"json": "application/json", "csv": "text/csv; charset=utf-8", "html": "text/html; charset=utf-8", "text": "text/plain; charset=utf-8"}
	ct, ok := types[format]
	if !ok {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "format must be json, csv, html or text", "code": "bad-format"})
		return
	}
	w.Header().Set("Content-Type", ct)
	if format != "html" {
		w.Header().Set("Content-Disposition", `attachment; filename="ebb-report.`+map[string]string{"json": "json", "csv": "csv", "text": "txt"}[format]+`"`)
	}
	switch format {
	case "json":
		_ = report.WriteJSON(w, rep)
	case "csv":
		_ = report.WriteCSV(w, rep)
	case "html":
		_ = report.WriteHTML(w, rep, last.Tree)
	case "text":
		_ = report.WriteText(w, rep, report.Width)
	}
}

func (s *Server) reveal(_ http.ResponseWriter, r *http.Request) (any, error) {
	var req api.PathRequest
	if err := decode(r, &req); err != nil {
		return nil, err
	}
	return nil, pathError(s.app.Reveal(req.Path))
}

func (s *Server) history(_ http.ResponseWriter, _ *http.Request) (any, error) {
	metas, err := s.app.History.List()
	if metas == nil {
		metas = []history.Meta{}
	}
	return api.HistoryResponse{Snapshots: metas}, err
}

func (s *Server) diff(_ http.ResponseWriter, r *http.Request) (any, error) {
	min, err := strconv.ParseUint(r.URL.Query().Get("minBytes"), 10, 64)
	if err != nil {
		min = 10_000_000
	}
	out, err := s.app.Diff(r.URL.Query().Get("from"), r.URL.Query().Get("to"), min)
	return out, pathError(err)
}

func (s *Server) saveSettings(_ http.ResponseWriter, r *http.Request) (any, error) {
	var body json.RawMessage
	if err := decode(r, &body); err != nil {
		return nil, err
	}
	local := s.master(r)
	changed := false
	saved, err := s.app.EditSettings(func(before api.Settings) (api.Settings, error) {
		draft := before
		draft.Protect = nil
		if err := json.Unmarshal(body, &draft); err != nil {
			return api.Settings{}, badRequest("invalid JSON body: " + err.Error())
		}
		if draft.Protect == nil {
			draft.Protect = before.Protect
		}
		if !local && slices.ContainsFunc(before.Protect, func(p string) bool { return !slices.Contains(draft.Protect, p) }) {
			return api.Settings{}, coded(http.StatusForbidden, "local-only", "only ebb on this machine can remove a protection")
		}
		changed = !slices.Equal(draft.Protect, before.Protect)
		return draft, nil
	})
	if err == nil && changed {
		s.Notify(api.EventProtectionChanged, nil)
	}
	return settingsWriteResult(saved, err)
}

func (s *Server) compareSettings(_ http.ResponseWriter, r *http.Request) (any, error) {
	var edit struct {
		Expected *api.Settings `json:"expected"`
		Desired  *api.Settings `json:"desired"`
	}
	if err := decode(r, &edit); err != nil {
		return nil, err
	}
	if edit.Expected == nil || edit.Desired == nil {
		return nil, badRequest("expected and desired settings are required")
	}
	saved, err := s.app.SaveSettingsIfCurrent(*edit.Expected, *edit.Desired)
	if err == nil && !slices.Equal(saved.Protect, edit.Expected.Protect) {
		s.Notify(api.EventProtectionChanged, nil)
	}
	return settingsWriteResult(saved, err)
}

func settingsWriteResult(out api.Settings, err error) (any, error) {
	var httpErr *httpError
	switch {
	case err == nil:
		return out, nil
	case errors.Is(err, app.ErrSettingsChanged):
		return nil, coded(http.StatusConflict, "settings-changed", err.Error())
	case errors.Is(err, app.ErrProtectionBusy):
		return nil, coded(http.StatusConflict, "cleanup-protection-busy", err.Error())
	case errors.Is(err, state.ErrLeaseBusy):
		return nil, coded(http.StatusConflict, "settings-busy", "another process is saving preferences; try again")
	case errors.As(err, &httpErr):
		return nil, httpErr
	default:
		return nil, badRequest(err.Error())
	}
}
