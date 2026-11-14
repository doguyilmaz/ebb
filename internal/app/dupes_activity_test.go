package app

import (
	"testing"

	"github.com/doguyilmaz/ebb/internal/dupes"
)

func TestDuplicateActivityDoesNotLoadOrObserveSavedResults(t *testing.T) {
	a, _ := testApp(t)
	a.dupes.last = &dupes.Result{Groups: []dupes.Group{{Size: 100, Copies: []dupes.Copy{{Path: "/dummy/a"}, {Path: "/dummy/b"}}}}}
	a.dupes.running = true
	a.dupes.progress = &dupes.Progress{Phase: "hash", Done: 2, Total: 4}
	activity := a.DuplicateActivity()
	if !activity.Running || activity.Progress == nil || activity.Progress.Done != 2 {
		t.Fatalf("activity missing: %+v", activity)
	}
	if activity.Result != nil || a.dupes.observed || a.dupes.file != nil {
		t.Fatal("startup activity must not load, expose or subscribe to saved results")
	}
	if len(a.dupes.last.Groups) != 1 {
		t.Fatal("the saved result was changed")
	}
}
