package walk

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"testing"
)

func inspectionFixture(t *testing.T) (string, string) {
	t.Helper()
	root := t.TempDir()
	path := filepath.Join(root, "Vendor", "Example.app")
	if err := os.MkdirAll(path, 0700); err != nil {
		t.Fatal(err)
	}
	return root, path
}

func TestNativeInspectionLocationBindsAncestorsWithoutUnrelatedSiblingChanges(t *testing.T) {
	root, path := inspectionFixture(t)
	proof, err := ReadInspectionLocation(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	resolved, err := filepath.EvalSymlinks(path)
	if err != nil {
		t.Fatal(err)
	}
	if proof.Path() != path || proof.ResolvedPath() != resolved || proof.Device() == 0 || len(proof.chain) < 3 {
		t.Fatalf("provenance: %+v", proof)
	}
	if err := proof.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, "Vendor", "unrelated.txt"), []byte("new sibling"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := proof.Revalidate(context.Background()); err != nil {
		t.Fatal("unrelated directory metadata invalidated target", err)
	}
	same, err := ReadInspectionLocation(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	if revision := proof.ObservationRevision(); revision == "" || revision != same.ObservationRevision() {
		t.Fatal("unrelated sibling changed the measured location revision")
	}
	if err := os.WriteFile(filepath.Join(path, "new-entry"), []byte("target changed"), 0600); err != nil {
		t.Fatal(err)
	}
	if proof.Revalidate(context.Background()) == nil {
		t.Fatal("changed target namespace retained old proof")
	}
}

func TestNativeInspectionLocationRejectsClientProofAndChangedFile(t *testing.T) {
	root := t.TempDir()
	path := filepath.Join(root, "data.plist")
	if err := os.WriteFile(path, []byte("before"), 0600); err != nil {
		t.Fatal(err)
	}
	proof, err := ReadInspectionLocation(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	data, err := json.Marshal(proof)
	if err != nil {
		t.Fatal(err)
	}
	if string(data) != "{}" {
		t.Fatalf("private provenance leaked: %s", data)
	}
	var decoded InspectionLocation
	if err := json.Unmarshal(data, &decoded); err != nil {
		t.Fatal(err)
	}
	if decoded.Revalidate(context.Background()) == nil || (InspectionLocation{}).Revalidate(context.Background()) == nil {
		t.Fatal("client supplied location became provenance")
	}
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte("after!"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.Chtimes(path, info.ModTime(), info.ModTime()); err != nil {
		t.Fatal(err)
	}
	if proof.Revalidate(context.Background()) == nil {
		t.Fatal("same-size/restored-mtime file changed unnoticed")
	}
	changed, err := ReadInspectionLocation(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	if revision := changed.ObservationRevision(); revision == "" || revision == proof.ObservationRevision() {
		t.Fatal("same-size/restored-mtime change kept the previous revision")
	}
	if decoded.ObservationRevision() != "" {
		t.Fatal("client supplied location has a revision")
	}
}

func TestNativeInspectionLocationTracksParentAliasesAndRejectsLeafLinks(t *testing.T) {
	root, path := inspectionFixture(t)
	alias := filepath.Join(root, "Shortcut")
	if err := os.Symlink(filepath.Dir(path), alias); err != nil {
		t.Fatal(err)
	}
	chosen := filepath.Join(alias, filepath.Base(path))
	proof, err := ReadInspectionLocation(context.Background(), chosen)
	if err != nil {
		t.Fatal(err)
	}
	if err := proof.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	other := filepath.Join(root, "Other")
	if err := os.MkdirAll(filepath.Join(other, filepath.Base(path)), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.Remove(alias); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(other, alias); err != nil {
		t.Fatal(err)
	}
	if proof.Revalidate(context.Background()) == nil {
		t.Fatal("redirected parent alias retained provenance")
	}
	leaf := filepath.Join(root, "Leaf.app")
	if err := os.Symlink(path, leaf); err != nil {
		t.Fatal(err)
	}
	if _, err := ReadInspectionLocation(context.Background(), leaf); err == nil {
		t.Fatal("leaf link followed")
	}
	fifo := filepath.Join(root, "pipe")
	if err := syscall.Mkfifo(fifo, 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := ReadInspectionLocation(context.Background(), fifo); err == nil {
		t.Fatal("named pipe accepted")
	}
}

func TestInspectionLocationRefusesNativeCloudDatalessMountAndUnknownMetadata(t *testing.T) {
	_, path := inspectionFixture(t)
	resolved, err := filepath.EvalSymlinks(path)
	if err != nil {
		t.Fatal(err)
	}
	parent := filepath.Dir(resolved)
	for _, kind := range []string{"cloud-ancestor", "dataless-ancestor", "target-mount", "unknown-ancestor", "ancestor-mount"} {
		t.Run(kind, func(t *testing.T) {
			proof, err := readInspectionLocation(context.Background(), path, func(current string, bindVolume bool) (inspectionLocationStamp, error) {
				stamp, err := inspectionLocationProofStat(current, bindVolume)
				if err != nil {
					return stamp, err
				}
				if current == parent {
					switch kind {
					case "cloud-ancestor":
						stamp.extended |= efIsSyncRoot
					case "dataless-ancestor":
						stamp.flags |= sfDataless
					case "unknown-ancestor":
						return stamp, syscall.ENOTSUP
					case "ancestor-mount":
						stamp.mount = true
					}
				}
				if current == resolved && kind == "target-mount" {
					stamp.mount = true
				}
				return stamp, nil
			})
			if kind == "ancestor-mount" {
				if err != nil || len(proof.chain) == 0 {
					t.Fatalf("a containing mounted disk is a valid provenance ancestor: %v", err)
				}
			} else if err == nil {
				t.Fatalf("unverified target accepted: %+v", proof)
			}
		})
	}
}

func TestInspectionLocationCancellationAndInputBounds(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := ReadInspectionLocation(ctx, "/missing"); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancellation: %v", err)
	}
	for _, path := range []string{"relative.app", "/tmp/../Example.app", "/bad\x00path", "/bad\xffpath", "/" + strings.Repeat("a", 4096)} {
		if _, err := ReadInspectionLocation(context.Background(), path); err == nil {
			t.Fatalf("invalid location accepted: %q", path)
		}
	}
	_, path := inspectionFixture(t)
	ctx, cancel = context.WithCancel(context.Background())
	defer cancel()
	calls := 0
	if _, err := readInspectionLocation(ctx, path, func(current string, bindVolume bool) (inspectionLocationStamp, error) {
		calls++
		stamp, err := inspectionLocationProofStat(current, bindVolume)
		cancel()
		return stamp, err
	}); !errors.Is(err, context.Canceled) || calls != 1 {
		t.Fatalf("cancellation between native calls: %v calls=%d", err, calls)
	}
}

func TestInspectionLocationDistinguishesVolumesWithTheSameObjectNumbers(t *testing.T) {
	_, path := inspectionFixture(t)
	ctx := context.Background()
	observed, err := ReadInspectionLocation(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	if observed.chain[0].volume == ([16]byte{}) {
		t.Fatal("selected descriptor has no bound volume UUID")
	}
	replacement, err := readInspectionLocation(ctx, path, func(current string, bindVolume bool) (inspectionLocationStamp, error) {
		stamp, err := inspectionLocationProofStat(current, bindVolume)
		if bindVolume {
			stamp.volume[0] ^= 1
		}
		return stamp, err
	})
	if err != nil {
		t.Fatal(err)
	}
	if replacement.SameObject(observed) || replacement.Contains(observed) ||
		replacement.ObservationRevision() == observed.ObservationRevision() {
		t.Fatal("a replacement volume matched the previous filesystem object")
	}
	if err := replacement.Revalidate(ctx); err == nil {
		t.Fatal("provenance accepted a different volume UUID with the same object numbers")
	}
}

func TestNativeInspectionLocationRejectsMountedRootAndAncestorReplacement(t *testing.T) {
	if _, err := ReadInspectionLocation(context.Background(), "/"); !errors.Is(err, ErrInspectionMountRoot) {
		t.Fatalf("mounted root returned %v", err)
	}
	root, path := inspectionFixture(t)
	proof, err := ReadInspectionLocation(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(filepath.Join(root, "Vendor"), filepath.Join(root, "Previous")); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(filepath.Join(root, "Vendor"), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(filepath.Join(root, "Previous", "Example.app"), path); err != nil {
		t.Fatal(err)
	}
	if proof.Revalidate(context.Background()) == nil {
		t.Fatal("replaced ancestor retained the old proof")
	}
}

func TestInspectionLocationRetainsCloudNamespaceBeforeParentAliasResolution(t *testing.T) {
	root, path := inspectionFixture(t)
	cloud := filepath.Join(root, "SyncNamespace")
	if err := os.Mkdir(cloud, 0700); err != nil {
		t.Fatal(err)
	}
	alias := filepath.Join(cloud, "OutsideLink")
	if err := os.Symlink(filepath.Dir(path), alias); err != nil {
		t.Fatal(err)
	}
	resolvedCloud, err := filepath.EvalSymlinks(cloud)
	if err != nil {
		t.Fatal(err)
	}
	chosen := filepath.Join(alias, filepath.Base(path))
	if _, err := readInspectionLocation(context.Background(), chosen, func(current string, bindVolume bool) (inspectionLocationStamp, error) {
		stamp, err := inspectionLocationProofStat(current, bindVolume)
		if current == resolvedCloud {
			stamp.extended |= efIsSyncRoot
		}
		return stamp, err
	}); err == nil {
		t.Fatal("full-path alias resolution hid the displayed cloud ancestor")
	}
}
