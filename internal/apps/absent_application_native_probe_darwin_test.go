//go:build darwin && cgo

package apps

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestNativeAbsentApplicationOwnedFixtureProbe(t *testing.T) {
	if os.Getenv("EBB_NATIVE_METADATA_PROBE") != "1" {
		t.Skip("explicit owned-app native absence probe")
	}
	var nonce [16]byte
	if _, err := rand.Read(nonce[:]); err != nil {
		t.Fatal(err)
	}
	id := "org.example.ebbOwnedAbsence." + hex.EncodeToString(nonce[:])
	home := t.TempDir()
	root := filepath.Join(home, "Applications")
	app := catalogueBundle(t, root, "Owned Probe.app", id)
	source := CatalogueSource{Directories: []string{root}}
	observation := presenceSnapshot(t, presenceCatalogue(t, source))
	trash := filepath.Join(home, ".Trash")
	if err := os.Mkdir(trash, 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(app, filepath.Join(trash, "Owned Probe.app")); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	env := sys.Override(sys.Real(), map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"})
	started := time.Now()
	_, _, err := observation.VerifyAbsent(ctx, env)
	if err != nil {
		t.Fatal("native absence check unavailable", err)
	}
	t.Logf("Owned absent-app check settled in %s; no app launched, registered or deleted", time.Since(started))
}
