package cli

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestSampleServiceReviewCLIExplainsRefusalWithoutWritingAChange(t *testing.T) {
	home := t.TempDir()
	t.Setenv(sys.HomeEnv, home)
	t.Setenv(sys.SandboxEnv, "1")
	for _, action := range []string{"install", "restart", "uninstall", "recover"} {
		var out, errOut bytes.Buffer
		code := Main([]string{"--home", home, "--json", "daemon", "review", action}, &out, &errOut)
		var review api.ServiceReview
		if code != 0 || json.Unmarshal(out.Bytes(), &review) != nil || review.Action != action || review.Available || review.Reason != "sample-workspace" {
			t.Fatalf("review %s: %d %s %s", action, code, out.String(), errOut.String())
		}
	}
	for _, name := range []string{"service-change.json", "service-change-backup.json", "service-wanted"} {
		if _, err := os.Stat(filepath.Join(home, ".local/state/ebb", name)); !os.IsNotExist(err) {
			t.Fatalf("sample review created %s", name)
		}
	}
}

func TestMalformedReviewFlagCannotQueueAServiceChange(t *testing.T) {
	home := t.TempDir()
	t.Setenv(sys.HomeEnv, home)
	t.Setenv(sys.SandboxEnv, "1")
	var out, errOut bytes.Buffer
	code := Main([]string{"--home", home, "--json", "daemon", "change", "restart", "--expected-review", "not-a-fingerprint"}, &out, &errOut)
	if code == 0 {
		t.Fatal("malformed review flag was accepted")
	}
	if _, err := os.Stat(filepath.Join(home, ".local/state/ebb/service-change.json")); !os.IsNotExist(err) {
		t.Fatal("malformed review queued work")
	}
}
