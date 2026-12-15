package cli

import (
	"bytes"
	"io"
	"strings"
	"testing"

	"github.com/spf13/cobra"

	"github.com/doguyilmaz/ebb/internal/server/assets"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestInterfaceChoiceIsExplicitAndSeparateFromLoginConsent(t *testing.T) {
	for _, tc := range []struct {
		input        string
		web, invalid bool
	}{{"\n", false, false}, {"m\n", false, false}, {"web\nn\n", true, false}, {"", false, true}, {"maybe\n", false, true}} {
		cmd := &cobra.Command{}
		cmd.SetIn(strings.NewReader(tc.input))
		cmd.SetErr(io.Discard)
		cmd.SetOut(io.Discard)
		web, err := chooseBrowser(cmd)
		if (err != nil) != tc.invalid || web != tc.web {
			t.Fatalf("choice %q: web=%v, err=%v", tc.input, web, err)
		}
		if web {
			if yes, ok := ask(cmd, "Start at login?"); !ok || yes {
				t.Fatal("the browser prompt consumed the service consent answer")
			}
		}
	}
}

func TestNativeOpenAndServeDoNotLaunchAnAbsentWebPage(t *testing.T) {
	if !assets.Native {
		t.Skip("native helper only")
	}
	t.Setenv(sys.HomeEnv, t.TempDir())
	t.Setenv(sys.SandboxEnv, "1")
	for _, tc := range []struct {
		args []string
		code int
	}{{[]string{"open", "--native"}, 0}, {[]string{"open", "--native", "--web"}, 1},
		{[]string{"open", "--native", "https://example.org"}, 1}, {[]string{"serve", "--open"}, 1}} {
		var output bytes.Buffer
		if code := Main(tc.args, &output, &output); code != tc.code || strings.Contains(output.String(), "#token=") {
			t.Errorf("%v returned %d or exposed a local token", tc.args, code)
		}
	}
}

func TestNeedsRefreshOnlyForAnOlderService(t *testing.T) {
	for _, tc := range []struct {
		name       string
		running    string
		current    string
		defCurrent bool
		want       bool
	}{
		{name: "older service", running: "v0.1.7", current: "v0.1.8", defCurrent: true, want: true},
		{name: "newer service", running: "v0.1.9", current: "v0.1.8", defCurrent: true, want: false},
		{name: "definition changed at same version", running: "v0.1.8", current: "v0.1.8", defCurrent: false, want: true},
		{name: "definition changed but service is newer", running: "v0.1.9", current: "v0.1.8", defCurrent: false, want: false},
		{name: "development build keeps definition refresh", running: "v0.1.8", current: "dev", defCurrent: false, want: true},
		{name: "unknown mismatch does not downgrade", running: "nightly", current: "v0.1.8", defCurrent: false, want: false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got := needsRefresh(tc.running, tc.current, tc.defCurrent); got != tc.want {
				t.Fatalf("needsRefresh(%q, %q, %t) = %t, want %t", tc.running, tc.current, tc.defCurrent, got, tc.want)
			}
		})
	}
}
