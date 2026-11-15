package api

import (
	"github.com/doguyilmaz/ebb/internal/apps"
	"time"
)

type AppCatalogueRequest struct {
	Paths []string `json:"paths,omitempty"`
}

type AppInspectionRequest struct {
	ID    string   `json:"id"`
	Path  string   `json:"path"`
	Paths []string `json:"paths,omitempty"`
}

type AppInspectionState struct {
	ID       string                  `json:"id"`
	Path     string                  `json:"path"`
	State    string                  `json:"state"` // running | cancelling | ready | cancelled | failed | expired
	Created  time.Time               `json:"created"`
	Expires  time.Time               `json:"expires"`
	Progress *Progress               `json:"progress,omitempty"`
	Report   *apps.InspectionSummary `json:"report,omitempty"`
	Error    string                  `json:"error,omitempty"`
}
