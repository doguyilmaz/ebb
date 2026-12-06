package api

import "github.com/doguyilmaz/ebb/internal/dupes"

// DuplicateActivity is bounded to the current operation's state and progress.
// Result groups deliberately have no field in the connection metadata contract.
type DuplicateActivity struct {
	Running  bool            `json:"running"`
	Stopped  bool            `json:"stopped"`
	Progress *dupes.Progress `json:"progress"`
	Error    string          `json:"error,omitempty"`
}
