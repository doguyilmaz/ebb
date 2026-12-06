package svc

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestNativeHelperDefinitionUsesItsActualBundleIdentifier(t *testing.T) {
	env, _ := fake(t)
	contents := filepath.Join(t.TempDir(), "ebb Native.app", "Contents")
	if err := os.MkdirAll(filepath.Join(contents, "Helpers"), 0o755); err != nil {
		t.Fatal(err)
	}
	doc := []byte(`<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.doguyilmaz.ebb.desktop.refined</string></dict></plist>`)
	if err := os.WriteFile(filepath.Join(contents, "Info.plist"), doc, 0o644); err != nil {
		t.Fatal(err)
	}
	// The non-cgo parser's plutil seam returns only this owned fixture.
	env.RunFn = func(_ string, name string, _ ...string) ([]byte, error) {
		if name != "plutil" {
			t.Fatalf("unexpected external action: %s", name)
		}
		return doc, nil
	}
	s := Service{Env: env, StateDir: "/state", Exe: filepath.Join(contents, "Helpers", "ebb"), UID: 501}
	_, definition := s.Definition()
	if !strings.Contains(definition, "<key>AssociatedBundleIdentifiers</key><array><string>com.doguyilmaz.ebb.desktop.refined</string></array>") {
		t.Fatalf("native owning app missing from definition: %s", definition)
	}
	if program([]byte(definition)) != s.Exe {
		t.Fatal("helper executable changed")
	}
	if err := os.Remove(filepath.Join(contents, "Info.plist")); err != nil {
		t.Fatal(err)
	}
	env.RunFn = nil
	_, definition = s.Definition()
	if strings.Contains(definition, "AssociatedBundleIdentifiers") {
		t.Fatal("missing native metadata must not inherit the classic app's ID")
	}
}
