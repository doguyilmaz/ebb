package volume

import (
	"runtime"
	"testing"
)

func TestDisksStartWithTheStartupDisk(t *testing.T) {
	ds := Disks()
	if runtime.GOOS != "darwin" {
		t.Skip("mount table is macOS's")
	}
	if len(ds) == 0 || !ds[0].Boot || ds[0].Path != "/System/Volumes/Data" || ds[0].Capacity == 0 {
		t.Fatalf("%+v", ds)
	}
	for _, d := range ds {
		if d.Path == "/" || d.Path == "/System/Volumes/VM" || d.Path == "/System/Volumes/Preboot" {
			t.Fatalf("hidden system volume listed: %+v", d)
		}
	}
}

func TestProviderLocationUsesDeepestLocalMount(t *testing.T) {
	table := []mount{{on: "/", local: true}, {on: "/Volumes/Work", local: true}, {on: "/Volumes/Work/Shared", local: false}, {on: "/net", local: true, fs: "autofs"}}
	for path, want := range map[string]bool{"/Users/Shared/Sync": true, "/Volumes/Work/File": true, "/Volumes/Work/Shared/a": false, "/Volumes/Work copy/a": false, "/Volumes/Missing": false, "/net/host": false, "relative": false} {
		if got := onLocalMount(path, table); got != want {
			t.Errorf("%s: local=%v", path, got)
		}
	}
}

func TestFolderDoesNotUseWholeDiskItemCount(t *testing.T) {
	if got := EstimatedItems(t.TempDir()); got != 0 {
		t.Fatalf("a folder received an estimate for the whole disk: %d", got)
	}
}
