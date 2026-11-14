package api

import "github.com/doguyilmaz/ebb/internal/clean"

// PlanReview is a live, unexecuted review. Approval does not mean execution;
// approved requests remain reachable until they run, expire or are discarded.
type PlanReview struct {
	Plan  clean.Plan `json:"plan"`
	State string     `json:"state"` // review | approved | running
}

type ReviewsResponse struct {
	Reviews []PlanReview `json:"reviews"`
}
