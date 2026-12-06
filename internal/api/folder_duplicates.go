package api

import (
	"time"

	"github.com/doguyilmaz/ebb/internal/dupes"
)

// FolderDuplicatesRequest starts a fresh inventory without requiring a saved
// disk scan. ID lets a retiring client cancel even if its start arrives late.
type FolderDuplicatesRequest struct {
	ID             string           `json:"id"`
	Path           string           `json:"path"`
	MinSize        uint64           `json:"minSize,omitempty"`
	ReferencePath  string           `json:"referencePath,omitempty"`
	ReferenceStamp *dupes.FileStamp `json:"referenceStamp,omitempty"`
}

type FolderDuplicatesState struct {
	ID        string                        `json:"id"`
	Path      string                        `json:"path"`
	State     string                        `json:"state"` // running | cancelling | ready | cancelled | failed | expired
	Created   time.Time                     `json:"created"`
	Expires   time.Time                     `json:"expires"`
	Discovery *Progress                     `json:"discovery,omitempty"`
	Content   *dupes.Progress               `json:"content,omitempty"`
	Inventory *dupes.FolderInventorySummary `json:"inventory,omitempty"`
	Result    *dupes.Result                 `json:"result,omitempty"`
	Error     string                        `json:"error,omitempty"`
	ErrorCode string                        `json:"errorCode,omitempty"`
}
