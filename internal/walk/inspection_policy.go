package walk

import (
	"context"
	"errors"
	"path/filepath"
	"slices"
	"strings"
	"sync/atomic"
	"time"
)

// InspectionPolicy applies only to private selected-path inventories. Skipped
// directories stay visible as incomplete boundary nodes and are never listed.
// Limits cover retained entry/name storage across all reader batches, including
// entries later folded, excluded or rejected. They are not a process RSS limit.
type InspectionPolicy struct {
	SkipNames, SkipExtensions []string
	SkipHiddenDirectories     bool
	SkipSyncedDirectories     bool
	RetainIndividualFiles     bool   // retain even empty/zero-allocation entries within the same budgets
	RetainLogicalSize         uint64 // also retain regular files of this nonzero exact size
	MaxEntries, MaxNameBytes  uint64
}

var ErrInspectionLimit = errors.New("this folder is too large for one targeted search; choose a smaller folder")

func (p *InspectionPolicy) excludes(name string) bool {
	if p == nil {
		return false
	}
	return p.SkipHiddenDirectories && strings.HasPrefix(name, ".") ||
		slices.ContainsFunc(p.SkipNames, func(value string) bool { return strings.EqualFold(value, name) }) ||
		slices.ContainsFunc(p.SkipExtensions, func(value string) bool { return strings.EqualFold(value, filepath.Ext(name)) })
}

// InspectWithPolicy never returns a partial inventory on cancellation or limit
// failure. Its tree retains FlagInspection and cannot replace a disk snapshot.
func InspectWithPolicy(ctx context.Context, opt Options, paths []string, policy InspectionPolicy, every time.Duration, progress func(Progress)) (*Result, error) {
	if policy.MaxEntries == 0 || policy.MaxNameBytes == 0 {
		return nil, errors.New("targeted inspection needs entry and name-storage limits")
	}
	policy.SkipNames = slices.Clone(policy.SkipNames)
	policy.SkipExtensions = slices.Clone(policy.SkipExtensions)
	ctx, cancel := context.WithCancelCause(ctx)
	defer cancel(nil)
	opt.inspectionPolicy = &policy
	opt.inspectionBudget = &inspectionBudget{maxEntries: policy.MaxEntries, maxNames: policy.MaxNameBytes, cancel: cancel}
	result, err := Inspect(ctx, opt, paths, every, progress)
	if cause := context.Cause(ctx); cause != nil {
		return nil, cause
	}
	if err != nil {
		return nil, err
	}
	return result, nil
}

type inspectionBudget struct {
	entries, names       atomic.Uint64
	maxEntries, maxNames uint64
	cancel               context.CancelCauseFunc
}

// reserve runs before readers append to their batches. Entries may be charged
// before a failed name reservation; failure cancels the whole inventory, so
// reservations never need to be returned or exposed as a partial success.
func (b *inspectionBudget) reserve(entries, names uint64) error {
	if b == nil {
		return nil
	}
	if !reserveInspection(&b.entries, entries, b.maxEntries) || !reserveInspection(&b.names, names, b.maxNames) {
		b.cancel(ErrInspectionLimit)
		return ErrInspectionLimit
	}
	return nil
}

func reserveInspection(counter *atomic.Uint64, amount, limit uint64) bool {
	for {
		current := counter.Load()
		if amount > limit-current {
			return false
		}
		if counter.CompareAndSwap(current, current+amount) {
			return true
		}
	}
}
