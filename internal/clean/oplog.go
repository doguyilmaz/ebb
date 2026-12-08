package clean

import (
	"bufio"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"sync"
	"time"
)

// Op is one action carried out, kept in an append-only log.
type Op struct {
	ID       string    `json:"id"`
	PlanID   string    `json:"planId"`
	Path     string    `json:"path"`
	Action   string    `json:"action"`
	Time     time.Time `json:"time"`
	Bytes    uint64    `json:"bytes"`
	Result   string    `json:"result"` // done | failed | refused
	Error    string    `json:"error,omitempty"`
	TrashURL string    `json:"trashUrl,omitempty"`
	// RetainedPath is the recorded location left by an incomplete deletion.
	RetainedPath string `json:"retainedPath,omitempty"`
	// Identity belongs to the final Trash entry, including cross-volume moves.
	// Older receipts deliberately cannot authorize an automatic restore.
	TrashIdentity string `json:"trashIdentity,omitempty"`
	// RestoreParentIdentity belongs to the original containing directory.
	RestoreParentIdentity string `json:"restoreParentIdentity,omitempty"`
	// LogError is returned with an in-memory receipt when Append failed. Such
	// a receipt cannot promise an automatic restore through the saved history.
	LogError string `json:"logError,omitempty"`
	// Recorded presentation only. Execution and restore use filesystem proofs,
	// never these app labels or relationships. Absent on older receipts.
	AppContext      *AppReviewContext       `json:"appContext,omitempty"`
	TrashOutcome    *TrashOutcome           `json:"trashOutcome,omitempty"`
	DuplicateReview *DuplicateReviewReceipt `json:"duplicateReview,omitempty"`
}

type OpLog struct {
	mu   sync.Mutex
	path string
}

func OpenOpLog(stateDir string) *OpLog { return &OpLog{path: filepath.Join(stateDir, "oplog.jsonl")} }

func (l *OpLog) Append(op Op) error {
	l.mu.Lock()
	defer l.mu.Unlock()
	if err := os.MkdirAll(filepath.Dir(l.path), 0o755); err != nil {
		return err
	}
	f, err := os.OpenFile(l.path, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o600)
	if err != nil {
		return err
	}
	defer f.Close()
	b, err := encodeHistoryOp(op)
	if err != nil {
		return err
	}
	_, err = f.Write(append(b, '\n'))
	return err
}

func encodeHistoryOp(op Op) ([]byte, error) {
	const trashHistoryBudget = 128 << 10
	b, err := json.Marshal(op)
	if err != nil || len(b) <= trashHistoryBudget || op.TrashOutcome == nil {
		return b, err
	}
	summary := *op.TrashOutcome
	op.TrashOutcome = &summary
	entries := summary.Entries
	summary.Entries = make([]TrashOutcomeEntry, 0, min(len(entries), 512))
	base, err := json.Marshal(op)
	if err != nil {
		return nil, err
	}
	size := len(base)
	// Keep reasons for items that remain before spending space on the names
	// of items that were fully deleted.
	for _, deleted := range []bool{false, true} {
		for _, entry := range entries {
			if (entry.State == trashRemoved) != deleted {
				continue
			}
			encoded, err := json.Marshal(entry)
			if err != nil {
				return nil, err
			}
			size += len(encoded) + 1
			if size > trashHistoryBudget {
				return json.Marshal(op)
			}
			summary.Entries = append(summary.Entries, entry)
		}
	}
	return json.Marshal(op)
}

// List returns up to limit ops, newest first.
func (l *OpLog) List(limit int) ([]Op, error) {
	l.mu.Lock()
	defer l.mu.Unlock()
	f, err := os.Open(l.path)
	if errors.Is(err, os.ErrNotExist) {
		return []Op{}, nil
	}
	if err != nil {
		return nil, err
	}
	defer f.Close()
	var ops []Op
	sc := bufio.NewScanner(f)
	sc.Buffer(make([]byte, 64<<10), 1<<20)
	for sc.Scan() {
		var op Op
		if json.Unmarshal(sc.Bytes(), &op) == nil {
			op.readLegacyRetainedPath()
			ops = append(ops, op)
		}
	}
	slices.Reverse(ops)
	if limit > 0 && len(ops) > limit {
		ops = ops[:limit]
	}
	return ops, sc.Err()
}
