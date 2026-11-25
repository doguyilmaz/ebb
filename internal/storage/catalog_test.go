package storage

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"reflect"
	"syscall"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

func TestCatalogSeparatesConventionsNativeFlagsAndUnknowns(t *testing.T) {
	var observed []string
	r := reader{
		now:   func() time.Time { return time.Unix(123, 0) },
		disks: func() []volume.Disk { return []volume.Disk{{Path: "/Volumes/Offline", Network: true, ReadOnly: true}} },
		names: func(_ context.Context, path string, limit int) ([]string, bool, error) {
			if path != "/home/Library/CloudStorage" || limit != 64 {
				t.Fatalf("unexpected discovery %q %d", path, limit)
			}
			return []string{"UnrecognizedProvider", "OnlineOnly", "Denied", "Alias", "Notes.txt"}, false, nil
		},
		observe: func(_ context.Context, path string) (walk.StorageFolder, error) {
			observed = append(observed, path)
			switch filepath.Base(path) {
			case "UnrecognizedProvider":
				return walk.StorageFolder{Device: 1, Inode: 2, SyncRoot: true}, nil
			case "OnlineOnly":
				return walk.StorageFolder{Device: 1, Inode: 3, Dataless: true}, nil
			case "Denied":
				return walk.StorageFolder{}, os.ErrPermission
			case "Alias":
				return walk.StorageFolder{}, syscall.ELOOP
			case "Notes.txt":
				return walk.StorageFolder{}, syscall.ENOTDIR
			case "MEGA":
				return walk.StorageFolder{Device: 1, Inode: 4}, nil
			default:
				return walk.StorageFolder{}, os.ErrNotExist
			}
		},
	}
	got, err := discover(context.Background(), "/home", r)
	if err != nil || len(got.Folders) != 5 || len(got.Issues) != 0 || got.Truncated || got.CheckedAt.Unix() != 123 {
		t.Fatalf("catalog: %+v %v", got, err)
	}
	byName := map[string]Folder{}
	for _, item := range got.Folders {
		byName[item.Name] = item
		if !item.CleanupProtected {
			t.Errorf("catalog omitted the cleanup protection for %q", item.Path)
		}
	}
	if !byName["UnrecognizedProvider"].Observation.NativeSyncRoot || byName["OnlineOnly"].State != "placeholder" ||
		byName["Denied"].Observation != nil || byName["Denied"].Reason != "permission-required" || byName["Alias"].Reason != "alias-not-followed" {
		t.Fatalf("lost metadata distinctions: %+v", byName)
	}
	if item := byName["MEGA"]; item.Origin != "conventional-location" || item.Observation.NativeSyncRoot {
		t.Fatalf("folder name became provider proof: %+v", item)
	}
	if len(observed) != 12 || !got.Disks[0].Network || !got.Disks[0].ReadOnly {
		t.Fatalf("unexpected observations or changed mount flags: %+v %+v", observed, got.Disks)
	}
}

func TestCatalogCapturesOnlyVerifiedLocalMounts(t *testing.T) {
	var captured []string
	r := reader{
		now: time.Now,
		disks: func() []volume.Disk {
			return []volume.Disk{{Path: "/Volumes/Ready", MountID: [2]int32{12, 17}}, {Path: "/Volumes/Offline", Network: true}, {Path: "/Volumes/Detached"}}
		},
		names:   func(context.Context, string, int) ([]string, bool, error) { return nil, false, os.ErrNotExist },
		observe: func(context.Context, string) (walk.StorageFolder, error) { return walk.StorageFolder{}, os.ErrNotExist },
		captureDisk: func(_ context.Context, path string, mountID [2]int32) (walk.MountedScanRoot, error) {
			captured = append(captured, path)
			if path == "/Volumes/Ready" {
				if mountID != [2]int32{12, 17} {
					t.Errorf("capture received wrong mount ID %v", mountID)
				}
				return walk.MountedScanRoot{Identity: "mac1:1:2:0:fixture", FS: "apfs", Capacity: 1024, Free: 512, ReadOnly: true}, nil
			}
			return walk.MountedScanRoot{}, walk.ErrScanRootChanged
		},
	}
	got, err := discover(context.Background(), "/home", r)
	if err != nil || len(got.Disks) != 3 || !reflect.DeepEqual(captured, []string{"/Volumes/Ready", "/Volumes/Detached"}) {
		t.Fatalf("mount observations: %+v %+v %v", got.Disks, captured, err)
	}
	if got.Disks[0].ScanIdentity != "mac1:1:2:0:fixture" || got.Disks[1].ScanIdentity != "" || got.Disks[2].ScanIdentity != "" {
		t.Fatalf("unverified mount gained an identity: %+v", got.Disks)
	}
	if disk := got.Disks[0]; disk.FS != "apfs" || disk.Capacity != 1024 || disk.Free != 512 || !disk.ReadOnly {
		t.Fatalf("verified row did not use metadata from the opened mount: %+v", disk)
	}
}

func TestCatalogBoundsDiscoveryAndRejectsEscapingNames(t *testing.T) {
	names := []string{"../outside", "/absolute", ".", "..", "", "nul\x00name", string([]byte{0xff})}
	for i := 0; i < 1000; i++ {
		names = append(names, fmt.Sprintf("Folder%d", i))
	}
	var paths []string
	r := reader{now: time.Now, disks: func() []volume.Disk { return nil },
		names: func(context.Context, string, int) ([]string, bool, error) { return names, false, nil },
		observe: func(_ context.Context, path string) (walk.StorageFolder, error) {
			paths = append(paths, path)
			return walk.StorageFolder{}, os.ErrNotExist
		}}
	got, err := discover(context.Background(), "/home", r)
	if err != nil || !got.Truncated || len(paths) != 64 || len(got.Issues) != 7 || got.Disks == nil || got.Folders == nil {
		t.Fatalf("bound/validation: %+v calls=%d err=%v", got, len(paths), err)
	}
	for _, path := range paths {
		relative, err := filepath.Rel("/home", path)
		if err != nil || !filepath.IsLocal(relative) {
			t.Fatalf("escaped discovery: %q", path)
		}
	}
}

func TestCatalogCancellationStopsBeforeNextCandidate(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	calls := 0
	r := reader{now: time.Now, disks: func() []volume.Disk { return nil },
		names: func(context.Context, string, int) ([]string, bool, error) {
			return []string{"First", "Second"}, false, nil
		},
		observe: func(context.Context, string) (walk.StorageFolder, error) {
			calls++
			cancel()
			return walk.StorageFolder{Device: 1, Inode: 2}, nil
		}}
	got, err := discover(ctx, "/home", r)
	if !errors.Is(err, context.Canceled) || calls != 1 || !reflect.DeepEqual(got, Catalog{}) {
		t.Fatalf("cancelled catalog escaped: %+v %v calls=%d", got, err, calls)
	}
}

func TestCatalogContainerFailureDoesNotBecomeEmptySuccess(t *testing.T) {
	r := reader{now: time.Now, disks: func() []volume.Disk { return nil },
		names:   func(context.Context, string, int) ([]string, bool, error) { return nil, false, os.ErrPermission },
		observe: func(context.Context, string) (walk.StorageFolder, error) { return walk.StorageFolder{}, os.ErrNotExist }}
	got, err := discover(context.Background(), "/home", r)
	if err != nil || len(got.Issues) != 1 || got.Issues[0].Reason != "permission-required" {
		t.Fatalf("hidden discovery failure: %+v %v", got, err)
	}
	for _, path := range []string{"", ".", "/home/../other", "/home\x00bad"} {
		if _, err := discover(context.Background(), path, reader{}); !errors.Is(err, os.ErrInvalid) {
			t.Fatalf("invalid home %q: %v", path, err)
		}
	}
}

func TestCatalogDoesNotInventConventionalFoldersWhenObservationFails(t *testing.T) {
	for _, failure := range []error{syscall.ELOOP, os.ErrPermission, errors.New("metadata read failed")} {
		t.Run(reason(failure), func(t *testing.T) {
			r := reader{now: time.Now, disks: func() []volume.Disk { return nil },
				names: func(context.Context, string, int) ([]string, bool, error) { return nil, false, nil },
				observe: func(_ context.Context, path string) (walk.StorageFolder, error) {
					return walk.StorageFolder{}, &os.PathError{Op: "observe", Path: path, Err: failure}
				}}
			got, err := discover(context.Background(), "/home", r)
			if err != nil || len(got.Folders) != 0 || len(got.Issues) != 7 {
				t.Fatalf("guessed names became folders, or incomplete discovery was hidden: %+v %v", got, err)
			}
			seen := map[string]bool{}
			for _, issue := range got.Issues {
				if issue.Reason != reason(failure) || seen[issue.Path] || !filepath.IsAbs(issue.Path) {
					t.Fatalf("lost per-location failure: %+v", got.Issues)
				}
				seen[issue.Path] = true
			}
		})
	}
}
