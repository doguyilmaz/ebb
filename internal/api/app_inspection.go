package api

import (
	"github.com/doguyilmaz/ebb/internal/apps"
	"time"
)

type AppCatalogueRequest struct {
	Paths []string `json:"paths,omitempty"`
}

type AppInspectionRequest struct {
	ID                       string                `json:"id"`
	Path                     string                `json:"path,omitempty"`
	Paths                    []string              `json:"paths,omitempty"`
	Presence                 *AppPresenceSelection `json:"presence,omitempty"`
	ExpectedMetadataRevision string                `json:"expectedMetadataRevision,omitempty"`
}

// AppPresenceSelection names helper-owned history, never client-owned past
// metadata. It is mutually exclusive with Path/Paths and requires fresh checks.
type AppPresenceSelection struct {
	Session   string `json:"session"`
	Candidate string `json:"candidate"`
}

type AppInspectionState struct {
	ID        string                  `json:"id"`
	Path      string                  `json:"path"`
	State     string                  `json:"state"` // running | cancelling | ready | cancelled | failed | expired
	Created   time.Time               `json:"created"`
	CheckedAt *time.Time              `json:"checkedAt,omitempty"`
	Expires   time.Time               `json:"expires"`
	Progress  *Progress               `json:"progress,omitempty"`
	Report    *apps.InspectionSummary `json:"report,omitempty"`
	Error     string                  `json:"error,omitempty"`
	ErrorCode string                  `json:"errorCode,omitempty"`
}
