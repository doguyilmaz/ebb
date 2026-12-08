package app

import (
	"crypto/rand"
	"github.com/doguyilmaz/ebb/internal/clean"
)

// The append-only log is authoritative when writable. Recent unsaved restore
// receipts keep clients truthful for this process lifetime without extra disk
// writes. Anchors preserve append order, including equal/backward clocks.
type restoreReceipt struct {
	operation clean.Op
	beforeID  string
}

const restoreReceiptLimit = 5000

func (a *App) rememberRestore(operation clean.Op, beforeID string) {
	a.mu.Lock()
	defer a.mu.Unlock()
	a.restoreReceiptRevision = rand.Text()
	for i, entry := range a.restoreReceipts {
		if entry.operation.ID == operation.ID {
			if beforeID == operation.ID {
				beforeID = entry.beforeID
			}
			a.restoreReceipts = append(a.restoreReceipts[:i], a.restoreReceipts[i+1:]...)
			break
		}
	}
	a.restoreReceipts = append([]restoreReceipt{{operation: operation, beforeID: beforeID}}, a.restoreReceipts...)
	if len(a.restoreReceipts) > restoreReceiptLimit {
		removed := a.restoreReceipts[len(a.restoreReceipts)-1]
		a.restoreReceipts = a.restoreReceipts[:restoreReceiptLimit]
		for i := range a.restoreReceipts {
			if a.restoreReceipts[i].beforeID == removed.operation.ID {
				a.restoreReceipts[i].beforeID = removed.beforeID
			}
		}
	}
}

func (a *App) mergeRestoreReceipts(saved []clean.Op, limit int) []clean.Op {
	a.mu.Lock()
	entries := append([]restoreReceipt(nil), a.restoreReceipts...)
	a.mu.Unlock()
	return mergeRestoreReceiptEntries(saved, entries, limit, true)
}

func mergeRestoreReceiptEntries(saved []clean.Op, entries []restoreReceipt, limit int, includeInitial bool) []clean.Op {
	if len(entries) == 0 {
		return saved
	}
	persisted := make(map[string]bool, len(saved))
	for _, op := range saved {
		persisted[op.ID] = true
	}
	before := make(map[string][]clean.Op)
	for _, entry := range entries {
		before[entry.beforeID] = append(before[entry.beforeID], entry.operation)
	}
	seen := make(map[string]bool)
	out := make([]clean.Op, 0, len(saved)+len(entries))
	full := func() bool { return limit > 0 && len(out) >= limit }
	var emitBefore func(string)
	emitBefore = func(id string) {
		for _, op := range before[id] {
			if full() {
				return
			}
			if seen[op.ID] {
				continue
			}
			seen[op.ID] = true
			if persisted[op.ID] {
				continue
			}
			emitBefore(op.ID)
			if !full() {
				out = append(out, op)
			}
		}
	}
	if includeInitial {
		emitBefore("")
	}
	for _, op := range saved {
		if full() {
			break
		}
		emitBefore(op.ID)
		if !full() {
			out = append(out, op)
		}
	}
	return out
}
