//go:build darwin && cgo

package sys

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"os"
	"testing"
	"time"
)

func TestNativeKnownLocationsOwnedIdentifierProbe(t *testing.T) {
	if os.Getenv("EBB_NATIVE_METADATA_PROBE") != "1" {
		t.Skip("explicit owned-identifier native metadata probe")
	}
	var nonce [16]byte
	if _, err := rand.Read(nonce[:]); err != nil {
		t.Fatal(err)
	}
	id := "org.example.ebbOwnedPresence." + hex.EncodeToString(nonce[:])
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	started := time.Now()
	paths, err := KnownApplicationLocations(ctx, Real(), id)
	if err != nil {
		t.Fatal("native registered/indexed lookup unavailable", err)
	}
	if len(paths) != 0 {
		t.Fatal("an unregistered unique owned identifier matched a location")
	}
	t.Logf("Owned native lookup settled in %s; no application launched or registered", time.Since(started))
}

func TestNativeRunningAppPIDStartAndOwnerProbe(t *testing.T) {
	if os.Getenv("EBB_NATIVE_METADATA_PROBE") != "1" {
		t.Skip("explicit read-only current-account process identity probe")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	processes, err := Processes(ctx, Real())
	if err != nil {
		t.Fatal(err)
	}
	seen := map[int]bool{}
	for _, process := range processes {
		if seen[process.PID] {
			continue
		}
		seen[process.PID] = true
		id, err := ProcessApplicationIdentifier(ctx, Real(), process)
		if err != nil {
			continue
		}
		if id == "" {
			t.Fatal("empty running application identifier")
		}
		changed := process
		changed.Started++
		if _, err := ProcessApplicationIdentifier(ctx, Real(), changed); err == nil {
			t.Fatal("mismatched kernel start accepted")
		}
		changed = process
		changed.UID++
		if _, err := ProcessApplicationIdentifier(ctx, Real(), changed); err == nil {
			t.Fatal("mismatched process owner accepted")
		}
		t.Log("Read-only OS app identity accepted its kernel observation and refused changed start/UID; no process changed")
		return
	}
	t.Fatal("no current-account OS app identity was available for the explicit probe")
}
