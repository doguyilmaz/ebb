package clean

const (
	trashRemoved     = "removed"
	trashKept        = "kept"
	trashIncomplete  = "incomplete"
	trashUnprocessed = "unprocessed"
)

// TrashOutcome records top-level results. Counts also cover entries omitted
// from a large saved history record.
type TrashOutcome struct {
	SizeUnestimated bool                `json:"sizeUnestimated,omitempty"`
	Removed         int                 `json:"removed"`
	Kept            int                 `json:"kept"`
	Incomplete      int                 `json:"incomplete"`
	Unprocessed     int                 `json:"unprocessed"`
	RemovedWithin   int                 `json:"removedWithin,omitempty"`
	Entries         []TrashOutcomeEntry `json:"entries"`
}

type TrashOutcomeEntry struct {
	Name          string `json:"name"`
	Folder        bool   `json:"folder"`
	State         string `json:"state"`
	Reason        string `json:"reason,omitempty"`
	RemovedWithin int    `json:"removedWithin,omitempty"`
}

func newTrashOutcome(item Item) *TrashOutcome {
	if item.Action.Kind != "empty-trash" || len(item.TrashContents) == 0 {
		return nil
	}
	outcome := &TrashOutcome{Entries: make([]TrashOutcomeEntry, len(item.TrashContents))}
	for i, branch := range item.TrashContents {
		if branch.KeptReason != "" && !item.TrashSizeScoped && item.Blocked == "" {
			outcome.SizeUnestimated = true
		}
		outcome.Entries[i] = TrashOutcomeEntry{Name: branch.Name, Folder: branch.Folder, State: trashUnprocessed}
	}
	return outcome
}

func (o *TrashOutcome) set(index int, state, reason string, removedWithin int) {
	if o == nil || index >= len(o.Entries) {
		return
	}
	entry := &o.Entries[index]
	entry.State, entry.Reason, entry.RemovedWithin = state, reason, removedWithin
}

func (o *TrashOutcome) tally() {
	if o == nil {
		return
	}
	for _, entry := range o.Entries {
		o.RemovedWithin += entry.RemovedWithin
		switch entry.State {
		case trashRemoved:
			o.Removed++
		case trashKept:
			o.Kept++
		case trashIncomplete:
			o.Incomplete++
		case trashUnprocessed:
			o.Unprocessed++
		}
	}
}
