package api

import (
	"time"

	"github.com/doguyilmaz/ebb/internal/dupes"
)

type ImageCatalogRequest struct {
	ID   string `json:"id"`
	Path string `json:"path"`
	Kind string `json:"kind,omitempty"` // empty for images, pdf for PDF documents
}

type ImageCatalogState struct {
	ID        string                       `json:"id"`
	Path      string                       `json:"path"`
	Kind      string                       `json:"kind,omitempty"`
	State     string                       `json:"state"`
	Created   time.Time                    `json:"created"`
	Expires   time.Time                    `json:"expires"`
	Discovery *Progress                    `json:"discovery,omitempty"`
	Summary   *dupes.ImageCandidateSummary `json:"summary,omitempty"`
	Error     string                       `json:"error,omitempty"`
}

type ImageCatalogPage struct {
	ID      string                   `json:"id"`
	Expires time.Time                `json:"expires"`
	Page    dupes.ImageCandidatePage `json:"page"`
}

type ImageCatalogCheckRequest struct {
	Paths []string `json:"paths"`
}

// A current metadata check, not content equality or removal authority.
type ImageCatalogCheck struct {
	ID         string                 `json:"id"`
	Root       string                 `json:"root"`
	Time       time.Time              `json:"time"`
	Expires    time.Time              `json:"expires"`
	Candidates []dupes.ImageCandidate `json:"candidates"`
}
