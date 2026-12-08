package app

import (
	"context"
	"slices"
	"strings"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/finding"
)

func pathFindingIDs(path string, findings []finding.Finding) []string {
	prefix := strings.TrimSuffix(path, "/") + "/"
	var ids []string
	for _, f := range findings {
		if slices.ContainsFunc(f.Targets, func(t finding.Target) bool {
			return t.Path == path || strings.HasPrefix(t.Path, prefix)
		}) {
			ids = append(ids, f.ID)
		}
	}
	return ids
}

// A folder row includes findings on the folder itself and anywhere below it.
// Index the returned rows so a large finding's targets are visited only once.
func attachItemFindings(ctx context.Context, items []api.Item, findings []finding.Finding) error {
	if len(items) == 0 || len(findings) == 0 {
		return ctx.Err()
	}
	// For a few rows or targets, direct checks avoid building a table.
	targets := 0
	for _, f := range findings {
		targets += len(f.Targets)
		if targets > 8 {
			break
		}
	}
	if min(len(items), targets) <= 8 {
		for i := range items {
			if err := ctx.Err(); err != nil {
				return err
			}
			items[i].Findings = pathFindingIDs(items[i].Path, findings)
		}
		return ctx.Err()
	}
	type matches struct {
		ids  []string
		last int
	}
	rows := make(map[string]matches, len(items))
	for _, item := range items {
		rows[item.Path] = matches{}
	}
	for i, f := range findings {
		mark := func(path string) {
			if hit, ok := rows[path]; ok && hit.last != i+1 {
				hit.ids = append(hit.ids, f.ID)
				hit.last = i + 1
				rows[path] = hit
			}
		}
		for j, target := range f.Targets {
			if j%128 == 0 {
				if err := ctx.Err(); err != nil {
					return err
				}
			}
			path := target.Path
			mark(path)
			for end := strings.LastIndexByte(path, '/'); end >= 0; end = strings.LastIndexByte(path, '/') {
				// Both "/project" and "/project/" contain "/project/file".
				mark(path[:end+1])
				path = path[:end]
				mark(path)
			}
		}
	}
	for i := range items {
		items[i].Findings = rows[items[i].Path].ids
	}
	return ctx.Err()
}
