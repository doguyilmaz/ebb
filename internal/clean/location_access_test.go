package clean

import (
	"bytes"
	"context"
	"os"
	"path/filepath"
	"syscall"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
)

func TestCleanupKeepsAnItemWhenAccessChangesAfterReview(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("requires unprivileged directory access")
	}
	env, home := sandboxEnv(t)
	dir := filepath.Join(home, "Cloud fixture", "Session")
	path := filepath.Join(dir, "recording.wav")
	mkfile(t, path, 64)
	want, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	before := planFor(t, env, path, finding.UserData)
	if before.Items[0].Blocked != "" {
		t.Fatal(before.Items[0].Blocked)
	}
	if err := os.Chmod(dir, 0); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { os.Chmod(dir, 0700) })

	blocked := planFor(t, env, path, finding.UserData)
	const reason = "access denied. Restore access to this location and review again"
	if blocked.Items[0].Blocked != reason || blocked.Bytes != 0 {
		t.Errorf("review: %+v", blocked)
	}
	var event Event
	res, err := executor(env).Execute(context.Background(), before, func(e Event) { event = e })
	if err != nil || res.Refused != 1 || res.Freed != 0 || len(res.Ops) != 1 ||
		res.Ops[0].Error != reason || res.Ops[0].TrashURL != "" || event.State != "refused" || event.Err != reason {
		t.Errorf("result %+v, event %+v, err %v", res, event, err)
	}
	if err := os.Chmod(dir, 0700); err != nil {
		t.Fatal(err)
	}
	got, err := os.ReadFile(path)
	if err != nil || !bytes.Equal(got, want) {
		t.Fatalf("kept file: %v", err)
	}
	if retry := planFor(t, env, path, finding.UserData); retry.Items[0].Blocked != "" {
		t.Fatalf("fresh review: %s", retry.Items[0].Blocked)
	}
}

func TestCleanupDistinguishesAReplacedParentFromAMissingItem(t *testing.T) {
	env, home := sandboxEnv(t)
	dir := filepath.Join(home, "Archive", "Batch")
	path := filepath.Join(dir, "copy")
	mkfile(t, path, 8)
	before := planFor(t, env, path, finding.UserData)
	if err := os.Rename(dir, dir+".saved"); err != nil {
		t.Fatal(err)
	}
	missing := planFor(t, env, path, finding.UserData)
	if got := missing.Items[0].Blocked; got != "item not found at this location" {
		t.Errorf("missing: %s", got)
	}
	mkfile(t, dir, 3)
	blocked := planFor(t, env, path, finding.UserData)
	const reason = "a parent location is not a folder. Check the path and review again"
	if blocked.Items[0].Blocked != reason {
		t.Errorf("review: %s", blocked.Items[0].Blocked)
	}
	res, err := executor(env).Execute(context.Background(), before, nil)
	if err != nil || res.Refused != 1 || len(res.Ops) != 1 || res.Ops[0].Error != reason || !exists(filepath.Join(dir+".saved", "copy")) {
		t.Fatalf("result: %+v, %v", res, err)
	}
}

func TestLocationReadReasonForUnavailableStorage(t *testing.T) {
	for _, errno := range []syscall.Errno{syscall.ESTALE, syscall.ENODEV, syscall.ENXIO, syscall.ENOTCONN, syscall.ETIMEDOUT} {
		err := &os.PathError{Op: "lstat", Path: "/Volumes/Archive/recording", Err: errno}
		if got := LocationReadReason(err); got != "storage location unavailable. Check its connection and review again" {
			t.Errorf("%v: %s", errno, got)
		}
	}
	if got := LocationReadReason(syscall.EIO); got != "could not verify this location. Check that it is accessible and review again" {
		t.Errorf("I/O error: %s", got)
	}
}
