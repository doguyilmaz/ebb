package server

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/clean"
)

func TestAppConfigurationReferencesUseTheLocalSavedReceipt(t *testing.T) {
	c := newClient(t)
	home := c.app.Env.Home()
	application := filepath.Join(home, "Applications", "Harbor Studio.app")
	if err := os.MkdirAll(filepath.Dir(application), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(home, ".zshrc"), []byte("# \""+application+"\"\n"), 0600); err != nil {
		t.Fatal(err)
	}
	op := clean.Op{ID: "70e000000715-0", PlanID: "70e000000715", Path: application, Action: "trash", Result: "done",
		TrashURL: filepath.Join(home, ".Trash", "Harbor Studio.app"), TrashIdentity: "fixture-record",
		AppContext: &clean.AppReviewContext{Name: "Harbor Studio", Role: "application"}}
	if err := c.app.OpLog().Append(op); err != nil {
		t.Fatal(err)
	}
	route := "/api/v1/ops/" + op.ID + "/configuration-references"
	if code := appInspectionHTTP(t, c, "GET", route, pairedToken(t, c), nil, nil); code != 403 {
		t.Fatalf("paired client reached private settings: %d", code)
	}
	var report app.AppConfigurationReferences
	if code := appInspectionHTTP(t, c, "GET", route+"?path=/untrusted", "secret", nil, &report); code != 200 ||
		report.OriginalPath != op.Path || report.OperationID != op.ID || len(report.Locations) != 1 || report.Locations[0].Line != 1 {
		t.Fatalf("saved-record check: %d %+v", code, report)
	}
	if code := appInspectionHTTP(t, c, "GET", "/api/v1/ops/70e000000000-0/configuration-references", "secret", nil, nil); code != 404 {
		t.Fatalf("unknown receipt: %d", code)
	}
	if err := os.Mkdir(application, 0700); err != nil {
		t.Fatal(err)
	}
	if code := appInspectionHTTP(t, c, "GET", route, "secret", nil, nil); code != 409 {
		t.Fatalf("checking a location in use again: %d", code)
	}
}
