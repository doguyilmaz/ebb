package dupes

import (
	"context"
	"errors"
)

// ReviewMatch is an explicit list of extra copies from exactly one match.
type ReviewMatch struct {
	KeepPath    string   `json:"keepPath"`
	TargetPaths []string `json:"targetPaths"`
}

type ReviewGroup struct {
	Group   Group
	Keep    string
	targets map[string]bool
}

func (g ReviewGroup) Includes(path string) bool {
	return path != g.Keep && (g.targets == nil || g.targets[path])
}

// ResolveReviewGroups validates membership against the original result. The
// legacy request supplies keepers only. An explicit request selects exact paths.
func ResolveReviewGroups(ctx context.Context, groups []Group, keepPaths []string, explicit []ReviewMatch) ([]ReviewGroup, error) {
	if explicit != nil && len(keepPaths) != 0 {
		return nil, errors.New("choose whole matches or specific copies")
	}
	if len(keepPaths) == 0 && len(explicit) == 0 {
		return nil, errors.New("choose a matching copy to review")
	}
	index := make(map[string]int)
	for n, group := range groups {
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		for _, copy := range group.Copies {
			if _, exists := index[copy.Path]; exists {
				return nil, errors.New("a duplicate result contains the same path more than once")
			}
			index[copy.Path] = n
		}
	}
	requests := explicit
	if requests == nil {
		requests = make([]ReviewMatch, len(keepPaths))
		for i, path := range keepPaths {
			requests[i].KeepPath = path
		}
	}
	selected := make([]ReviewGroup, 0, len(requests))
	seen := make(map[int]bool, len(requests))
	for _, request := range requests {
		n, ok := index[request.KeepPath]
		if !ok || seen[n] || len(groups[n].Copies) < 2 {
			return nil, errors.New("choose exactly one copy to keep in each selected match")
		}
		seen[n] = true
		match := ReviewGroup{Group: groups[n], Keep: request.KeepPath}
		if explicit != nil {
			if len(request.TargetPaths) == 0 || len(request.TargetPaths) >= len(match.Group.Copies) {
				return nil, errors.New("choose at least one extra copy and keep its reference copy")
			}
			match.targets = make(map[string]bool, len(request.TargetPaths))
			for _, path := range request.TargetPaths {
				indexed, found := index[path]
				if !found || indexed != n || path == request.KeepPath || match.targets[path] {
					return nil, errors.New("each selected copy must be a distinct extra from its keeper’s match")
				}
				match.targets[path] = true
			}
		}
		selected = append(selected, match)
	}
	return selected, nil
}
