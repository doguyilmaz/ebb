package app

import (
	"context"
	"encoding/json"
	"log"
	"time"
)

type scanTimingKey struct{}

// Scan timing is opt-in for local diagnostics. It records stages and counts
// without paths, file names or the contents of a failed operation.
type scanTiming struct {
	start time.Time
	ms    map[string]float64
}

func (a *App) beginScanTiming(ctx context.Context) (context.Context, *scanTiming) {
	if a.Env.Getenv("EBB_SCAN_TIMING") != "1" {
		return ctx, nil
	}
	timing := &scanTiming{start: time.Now(), ms: make(map[string]float64)}
	return context.WithValue(ctx, scanTimingKey{}, timing), timing
}

func timingForScan(ctx context.Context) *scanTiming {
	timing, _ := ctx.Value(scanTimingKey{}).(*scanTiming)
	return timing
}

func (t *scanTiming) begin() time.Time {
	if t == nil {
		return time.Time{}
	}
	return time.Now()
}

func (t *scanTiming) record(stage string, start time.Time) {
	if t != nil {
		t.ms[stage] += float64(time.Since(start)) / float64(time.Millisecond)
	}
}

func (t *scanTiming) check(stage string, check func() bool) bool {
	start := t.begin()
	ok := check()
	t.record(stage, start)
	return ok
}

func (t *scanTiming) finish(result *ScanResult) {
	t.record("total", t.start)
	sample := struct {
		ScanID      string             `json:"scanId,omitempty"`
		Incremental bool               `json:"incremental"`
		Published   bool               `json:"published"`
		StageMS     map[string]float64 `json:"stageMs"`
	}{StageMS: t.ms}
	if result != nil {
		sample.ScanID = result.Meta.ID
		sample.Incremental = result.Meta.Incremental
		sample.Published = true
	}
	if encoded, err := json.Marshal(sample); err == nil {
		log.Printf("ebb scan timing %s", encoded)
	}
}
