package volume

import (
	"errors"
	"time"
)

var ErrCurrentUnavailable = errors.New("current capacity could not be verified for the scanned volume")

// CurrentCapacity is a separate measurement, never a replacement for the
// saved scan's APFS accounting, file totals or history.
type CurrentCapacity struct {
	ScanID    string    `json:"scanId"`
	Root      string    `json:"root"`
	CheckedAt time.Time `json:"checkedAt"`
	Capacity  uint64    `json:"capacity"`
	Used      uint64    `json:"used"`
	Free      uint64    `json:"free"`
}
