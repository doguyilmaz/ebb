package cli

import (
	"bytes"
	"encoding/json"
	"path/filepath"
	"runtime"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/server/assets"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/svc"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestDaemonPauseIsVisibleAndOpenDoesNotResumeIt(t *testing.T) {
	if runtime.GOOS != "darwin" {
		t.Skip("macOS service")
	}
	t.Setenv(sys.HomeEnv, t.TempDir())
	t.Setenv(sys.SandboxEnv, "1")
	service := svc.Local(sys.Real())
	path, definition := service.Definition()
	if err := state.WriteAtomic(path, []byte(definition), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := state.WriteAtomic(filepath.Join(service.StateDir, "service-paused"), nil, 0o600); err != nil {
		t.Fatal(err)
	}
	var out bytes.Buffer
	if Main([]string{"daemon", "status"}, &out, &out) != 0 || !strings.Contains(out.String(), "paused") || !strings.Contains(out.String(), "ebb daemon start") {
		t.Fatal("missing pause or resume guidance")
	}
	out.Reset()
	var status api.Daemon
	if Main([]string{"daemon", "status", "--json"}, &out, &out) != 0 || json.Unmarshal(out.Bytes(), &status) != nil || !status.Paused || status.Running || !status.Installed {
		t.Fatal("unexpected paused status")
	}
	if !assets.Native {
		out.Reset()
		if Main([]string{"open", "--yes"}, &out, &out) == 0 || !strings.Contains(out.String(), svc.ErrPaused.Error()) {
			t.Fatal("open did not respect the pause")
		}
	}
	for _, action := range []string{"start", "stop"} {
		out.Reset()
		if Main([]string{"daemon", action}, &out, &out) == 0 || !strings.Contains(out.String(), sys.ErrSandbox.Error()) {
			t.Fatalf("daemon %s was unavailable or changed a sandbox", action)
		}
	}
}
