package api

import (
	"time"

	"github.com/doguyilmaz/ebb/internal/apps"
)

type AppPresenceRequest struct {
	ID    string   `json:"id"`
	Paths []string `json:"paths,omitempty"`
}

type AppPresenceState struct {
	ID         string                   `json:"id"`
	State      string                   `json:"state"` // starting | refreshing | watching | needs-refresh
	Created    time.Time                `json:"created"`
	Expires    time.Time                `json:"expires"`
	Checked    *time.Time               `json:"checked,omitempty"`
	Locations  []string                 `json:"locations"`
	Candidates []apps.PresenceCandidate `json:"candidates"`
	Issues     []apps.CatalogueIssue    `json:"issues,omitempty"`
	Error      string                   `json:"error,omitempty"`
}
