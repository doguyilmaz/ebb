//go:build !ebb_desktop

package server

import (
	"net/http"

	"github.com/doguyilmaz/ebb/internal/report"
)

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
