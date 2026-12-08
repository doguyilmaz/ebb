package apps

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestConfigurationReferenceBoundariesAndEscapedPaths(t *testing.T) {
	for _, test := range []struct {
		line string
		want bool
	}{
		{`alias tool="/Applications/My App.app/Contents/MacOS/tool"`, true},
		{`# /Applications/My App.app`, true},
		{`/Applications/My App.app-old`, false},
		{`/else/Applications/My App.app`, false},
		{`https://example.test/Applications/My App.app`, false},
		{`prefix/Applications/My App.app; "/Applications/My App.app"`, true},
	} {
		if got := hasPathReference([]byte(test.line), "/Applications/My App.app"); got != test.want {
			t.Errorf("%q matched %t, want %t", test.line, got, test.want)
		}
	}
	home := t.TempDir()
	toolConfig := filepath.Join(home, ".cursor")
	if err := os.Mkdir(toolConfig, 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(toolConfig, "mcp.json"), []byte(`{"path":"\/Applications\/My App.app\/Contents\/MacOS\/tool"}`), 0600); err != nil {
		t.Fatal(err)
	}
	large := filepath.Join(home, ".bashrc")
	if err := os.WriteFile(large, []byte(strings.Repeat("x", relatedMetadataMaxBytes+1)), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.Link(filepath.Join(toolConfig, "mcp.json"), filepath.Join(home, ".profile")); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(home, ".zshrc"), []byte(strings.Repeat("/Applications/My App.app\n", 101)), 0600); err != nil {
		t.Fatal(err)
	}
	report, err := FindConfigurationReferences(context.Background(), home, []string{"/Applications/My App.app"})
	if err != nil || !report.Limited || len(report.Locations) != 100 || report.Locations[99].Line != 100 || report.FilesChecked != 1 {
		t.Fatalf("bounded report: %+v %v", report, err)
	}
	if err := os.Remove(filepath.Join(home, ".zshrc")); err != nil {
		t.Fatal(err)
	}
	report, err = FindConfigurationReferences(context.Background(), home, []string{"/Applications/My App.app"})
	if err != nil || report.FilesSkipped != 3 || report.FilesChecked != 0 || len(report.Locations) != 0 {
		t.Fatalf("linked and oversized configurations must be skipped: %+v %v", report, err)
	}
	if err := os.Remove(filepath.Join(home, ".profile")); err != nil {
		t.Fatal(err)
	}
	report, err = FindConfigurationReferences(context.Background(), home, []string{"/Applications/My App.app"})
	if err != nil || report.FilesSkipped != 1 || report.FilesChecked != 1 || len(report.Locations) != 1 || report.Locations[0].Line != 1 {
		t.Fatalf("escaped reference: %+v %v", report, err)
	}
}
