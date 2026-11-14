package app

import (
	"context"
	"errors"
	"testing"

	"github.com/doguyilmaz/ebb/internal/clean"
)

func TestOperationPagesMergeTemporaryReceiptsAtTheirSavedAnchors(t *testing.T) {
	a, _ := cleanApp(t)
	for _, id := range []string{"a", "b", "c"} {
		if err := a.OpLog().Append(clean.Op{ID: id}); err != nil {
			t.Fatal(err)
		}
	}
	a.rememberRestore(clean.Op{ID: "undo-a"}, "a")
	a.rememberRestore(clean.Op{ID: "undo-b"}, "b")
	var ids []string
	cursor := ""
	for {
		page, err := a.OpsPage(context.Background(), cursor, 1)
		if err != nil {
			t.Fatal(err)
		}
		for _, op := range page.Ops {
			ids = append(ids, op.ID)
		}
		cursor = page.NextCursor
		if cursor == "" {
			break
		}
	}
	want := []string{"c", "undo-b", "b", "undo-a", "a"}
	if len(ids) != len(want) {
		t.Fatalf("%v", ids)
	}
	for i := range ids {
		if ids[i] != want[i] {
			t.Fatalf("%v want %v", ids, want)
		}
	}
}

func TestOperationCursorRequiresRefreshAfterATemporaryRestore(t *testing.T) {
	a, _ := cleanApp(t)
	for _, id := range []string{"a", "b"} {
		if err := a.OpLog().Append(clean.Op{ID: id}); err != nil {
			t.Fatal(err)
		}
	}
	first, err := a.OpsPage(context.Background(), "", 1)
	if err != nil {
		t.Fatal(err)
	}
	a.rememberRestore(clean.Op{ID: "undo-b"}, "b")
	if _, err := a.OpsPage(context.Background(), first.NextCursor, 1); !errors.Is(err, clean.ErrHistoryCursor) {
		t.Fatalf("stale session history accepted: %v", err)
	}
	fresh, err := a.OpsPage(context.Background(), "", 1)
	if err != nil || len(fresh.Ops) != 2 || fresh.Ops[0].ID != "undo-b" {
		t.Fatalf("refresh: %+v %v", fresh, err)
	}
}
