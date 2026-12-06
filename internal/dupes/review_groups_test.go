package dupes

import (
	"context"
	"testing"
)

func TestResolveReviewGroupsRejectsAmbiguousOrUnrelatedTargets(t *testing.T) {
	groups := []Group{
		{Copies: []Copy{{Path: "/a"}, {Path: "/b"}, {Path: "/c"}}},
		{Copies: []Copy{{Path: "/d"}, {Path: "/e"}}},
	}
	ctx := context.Background()
	cases := []struct {
		keepers  []string
		explicit []ReviewMatch
	}{
		{[]string{"/a"}, []ReviewMatch{}},
		{nil, []ReviewMatch{{KeepPath: "/a"}}},
		{nil, []ReviewMatch{{KeepPath: "/a", TargetPaths: []string{"/a"}}}},
		{nil, []ReviewMatch{{KeepPath: "/a", TargetPaths: []string{"/b", "/b"}}}},
		{nil, []ReviewMatch{{KeepPath: "/a", TargetPaths: []string{"/d"}}}},
		{nil, []ReviewMatch{{KeepPath: "/a", TargetPaths: []string{"/unknown"}}}},
		{nil, []ReviewMatch{{KeepPath: "/a", TargetPaths: []string{"/b"}}, {KeepPath: "/c", TargetPaths: []string{"/b"}}}},
	}
	for i, tc := range cases {
		if got, err := ResolveReviewGroups(ctx, groups, tc.keepers, tc.explicit); err == nil {
			t.Fatalf("invalid selection %d accepted: %+v", i, got)
		}
	}
	got, err := ResolveReviewGroups(ctx, groups, nil, []ReviewMatch{{KeepPath: "/a", TargetPaths: []string{"/c"}}})
	if err != nil || len(got) != 1 || !got[0].Includes("/c") || got[0].Includes("/a") || got[0].Includes("/b") {
		t.Fatalf("explicit selection: %+v %v", got, err)
	}
}
