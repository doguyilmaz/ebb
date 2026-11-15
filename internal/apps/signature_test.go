package apps

import (
	"context"
	"slices"
	"testing"
)

func TestSignatureGroupsAreBoundedIdentifiersAndNeverPaths(t *testing.T) {
	value := normalizeAppSignature(AppSignature{State: "recorded", Complete: true, Groups: []string{"group.org.example.suite", "ABCDE12345.org.example.suite", "group.org.example.suite", "../outside", "group..empty", "group.example/path", "group.example\\path", "group.example:disk", "group.example\x00data"}})
	if value.Complete || !slices.Equal(value.Groups, []string{"ABCDE12345.org.example.suite", "group.org.example.suite"}) {
		t.Fatalf("unsupported group metadata: %+v", value)
	}
	for _, state := range []string{"unsigned", "unavailable", "future"} {
		got := normalizeAppSignature(AppSignature{State: state, Groups: []string{"group.org.example.suite"}, Complete: true})
		if len(got.Groups) != 0 {
			t.Fatalf("unknown/unsigned state supplies group claims: %+v", got)
		}
	}
	groups := make([]string, 65)
	for index := range groups {
		groups[index] = "group.org.example.suite"
	}
	if normalizeAppSignature(AppSignature{State: "recorded", Groups: groups, Complete: true}).Complete {
		t.Fatal("truncated groups must be explicit")
	}
}

func TestCancelledSignatureReadDoesNotOpenTheBundle(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := readAppSignature(ctx, Bundle{Path: "/not-an-owned-bundle"}); err != context.Canceled {
		t.Fatalf("cancelled metadata read: %v", err)
	}
}
