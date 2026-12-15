package daemon

import (
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/finding"
)

func TestOnlyNewReviewableSuggestionsTriggerAnAlert(t *testing.T) {
	makeItem := func(id string) api.FindingView {
		return api.FindingView{Finding: finding.Finding{ID: id, Targets: []finding.Target{{Path: "/fixture"}}, Actions: []finding.Action{{Kind: "trash"}}}}
	}
	old, added, ignored, manual, kept := makeItem("old"), makeItem("added"), makeItem("ignored"), makeItem("manual"), makeItem("kept")
	ignored.Ignored = true
	manual.Actions[0].Kind = "manual"
	kept.Protection = &api.FindingProtection{KeptLocations: 1}
	next := reviewableSuggestions([]api.FindingView{old, added, added, ignored, manual, kept})
	if len(next) != 2 || !next["added"] || !next["old"] {
		t.Fatalf("unexpected suggestions: %v", next)
	}
	if newSuggestions(nil, next) != 0 || newSuggestions(next, nil) != 0 || newSuggestions(next, next) != 0 || newSuggestions(map[string]bool{"old": true}, next) != 1 {
		t.Fatal("missing or repeated alert")
	}
}
