package app

import (
	"context"
	"github.com/doguyilmaz/ebb/internal/detect"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/rules"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
	"time"
)

func (a *App) inspectFindings(ctx context.Context, t *tree.Tree, vol volume.Breakdown, now time.Time) ([]finding.Finding, []error) {
	cfg := a.Config()
	var large rules.Size
	_ = large.UnmarshalText([]byte(cfg.Scan.LargeFile))
	dc := &detect.Context{Tree: t, Volume: vol, Env: a.Env, Rules: a.Rules, History: a.History, Links: a.Links,
		Now: now, StaleAfter: time.Duration(cfg.Scan.StaleDays) * 24 * time.Hour, LargeFile: uint64(large)}
	return detect.Run(ctx, dc)
}
