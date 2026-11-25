package app

import (
	"context"
	"time"

	"github.com/doguyilmaz/ebb/internal/detect"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/rules"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
)

func (a *App) inspectFindings(ctx context.Context, t *tree.Tree, vol volume.Breakdown, now time.Time, rootIdentity string) ([]finding.Finding, []error) {
	cfg := a.Config()
	var large rules.Size
	_ = large.UnmarshalText([]byte(cfg.Scan.LargeFile))
	env, validateHome := a.inspectionEnvironment(t)
	if err := validateHome(); err != nil {
		return nil, []error{err}
	}
	dc := &detect.Context{Tree: t, Volume: vol, Env: env, Rules: a.Rules, History: a.History, Links: a.Links,
		Now: now, RootIdentity: rootIdentity, StaleAfter: time.Duration(cfg.Scan.StaleDays) * 24 * time.Hour, LargeFile: uint64(large)}
	findings, errs := detect.Run(ctx, dc)
	if err := validateHome(); err != nil {
		return nil, append(errs, err)
	}
	return findings, errs
}
