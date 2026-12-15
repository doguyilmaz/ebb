package volume

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/sys"
)

func TestParseAPFS(t *testing.T) {
	raw, err := os.ReadFile("testdata/apfs-list.json")
	if err != nil {
		t.Fatal(err)
	}
	var b Breakdown
	if err := applyAPFS(&b, raw, "disk3s5"); err != nil {
		t.Fatal(err)
	}
	if b.Capacity != 494384795648 || b.Free != 34654007296 || b.Used != 494384795648-34654007296 {
		t.Fatalf("container %+v", b)
	}
	if b.DataUsed != 425555922944 || b.SystemUsed != 12643491840 {
		t.Fatalf("volumes %+v", b)
	}
	var vm uint64
	for _, o := range b.Others {
		if o.Role == "VM" {
			vm = o.Used
		}
		if o.Role == "Data" || o.Role == "System" {
			t.Fatalf("data/system must not be listed as others: %+v", o)
		}
	}
	if vm != 10741170176 {
		t.Fatalf("vm %d in %+v", vm, b.Others)
	}
	if err := applyAPFS(&b, raw, "disk99"); err == nil {
		t.Fatal("unknown device must be an error")
	}
}

func TestParseSnapshots(t *testing.T) {
	raw, _ := os.ReadFile("testdata/tmutil.txt")
	snaps := parseSnapshots(raw)
	if len(snaps) != 2 || !snaps[1].Date.Equal(time.Date(2026, 10, 11, 22, 10, 5, 0, time.Local)) {
		t.Fatalf("snapshots %+v", snaps)
	}
	if snaps[0].Name != "com.apple.TimeMachine.2026-10-10-101500.local" {
		t.Fatal(snaps[0].Name)
	}
}

func TestAttributeNotVisible(t *testing.T) {
	b := Breakdown{DataUsed: 100}
	b.Attribute(70)
	if b.Scanned != 70 || b.NotVisible != 30 {
		t.Fatalf("%+v", b)
	}
	b.Attribute(120)
	if b.NotVisible != 0 {
		t.Fatalf("over-attribution must floor at 0: %+v", b)
	}
}

func TestFirmlinksDisplay(t *testing.T) {
	f := filepath.Join(t.TempDir(), "firmlinks")
	os.WriteFile(f, []byte("/Users\tUsers\n/Applications\tApplications\n/System/Library/Caches\tSystem/Library/Caches\n"), 0o644)
	fl := LoadFirmlinks(f, "/System/Volumes/Data")
	for dir, want := range map[string]bool{
		"/System/Volumes/Data":                       false,
		"/System/Volumes/Data/System/Library":        false,
		"/System/Volumes/Data/System/Library/Caches": true,
		"/System/Volumes/Data/Users/sample":          true,
		"/System/Volumes/Data/Users2":                true,
		"/Users/sample":                              true,
	} {
		if fl.SharedChildPrefix(dir) != want {
			t.Errorf("SharedChildPrefix(%q) should be %t", dir, want)
		}
	}
	cases := map[string]string{
		"/System/Volumes/Data/Users/a":                 "/Users/a",
		"/System/Volumes/Data/Users":                   "/Users",
		"/System/Volumes/Data/System/Library/Caches/x": "/System/Library/Caches/x",
		"/System/Volumes/Data/.Spotlight-V100":         "/System/Volumes/Data/.Spotlight-V100",
		"/Users2/x":                                    "/Users2/x",
	}
	for in, want := range cases {
		if got := fl.Display(in); got != want {
			t.Errorf("Display(%q) = %q, want %q", in, got, want)
		}
		if got := fl.Real(fl.Display(in)); got != in {
			t.Errorf("Real(Display(%q)) = %q", in, got)
		}
	}
	if got := LoadFirmlinks(filepath.Join(t.TempDir(), "missing"), "/x").Display("/x/Users"); got != "/x/Users" {
		t.Fatalf("missing table must be identity: %q", got)
	}
}

func TestInspectSandboxed(t *testing.T) {
	env := &sys.Fake{HomeDir: t.TempDir(), GOOS: "darwin", RunFn: func(dir, name string, args ...string) ([]byte, error) {
		return nil, sys.ErrSandbox
	}}
	b, err := Inspect(context.Background(), env, t.TempDir(), nil)
	if err != nil {
		t.Fatal(err)
	}
	if b.Capacity == 0 || b.Used == 0 || b.DataUsed == 0 {
		t.Fatalf("statfs fallback missing: %+v", b)
	}
}

func TestInspectReadsSnapshotsWhileAPFSIsPending(t *testing.T) {
	root := t.TempDir()
	raw, err := os.ReadFile("testdata/tmutil.txt")
	if err != nil {
		t.Fatal(err)
	}
	diskStarted, snapshotsStarted := make(chan struct{}), make(chan struct{})
	allowDisk := make(chan struct{}, 1)
	defer close(allowDisk)
	env := &sys.Fake{HomeDir: root, GOOS: "darwin", RunFn: func(dir, name string, args ...string) ([]byte, error) {
		switch name {
		case "diskutil":
			close(diskStarted)
			<-allowDisk
			return nil, sys.ErrSandbox
		case "tmutil":
			close(snapshotsStarted)
			return raw, nil
		default:
			return nil, sys.ErrSandbox
		}
	}}
	type result struct {
		volume Breakdown
		err    error
	}
	done := make(chan result, 1)
	go func() {
		volume, err := Inspect(context.Background(), env, root, nil)
		done <- result{volume, err}
	}()
	timer := time.NewTimer(2 * time.Second)
	defer timer.Stop()
	for _, started := range []<-chan struct{}{diskStarted, snapshotsStarted} {
		select {
		case <-started:
		case <-timer.C:
			t.Fatal("snapshot query must start while the APFS query is pending")
		}
	}
	allowDisk <- struct{}{}
	select {
	case outcome := <-done:
		if outcome.err != nil || outcome.volume.Capacity == 0 || len(outcome.volume.Snapshots) != 2 {
			t.Fatalf("snapshot or statfs result lost after APFS query failed: %+v", outcome)
		}
	case <-timer.C:
		t.Fatal("volume inspection did not finish")
	}
}

func TestFullDiskAccessProbe(t *testing.T) {
	home := t.TempDir()
	if HasFullDiskAccess(home) {
		t.Fatal("no TCC.db must mean no access")
	}
	db := filepath.Join(home, "Library", "Application Support", "com.apple.TCC", "TCC.db")
	os.MkdirAll(filepath.Dir(db), 0o755)
	os.WriteFile(db, []byte("x"), 0o644)
	if !HasFullDiskAccess(home) {
		t.Fatal("readable TCC.db means access")
	}
}

func TestContainerHintOnlyForWholeVolumeIdentifiers(t *testing.T) {
	for dev, want := range map[string]string{
		"disk3s5": "disk3", "disk12s34": "disk12", "disk0": "", "disk3s5s1": "",
		"disk3s": "", "disks5": "", "disk-1s1": "", "disk1s2/other": "", "/dev/disk1s2": "", "remote:disk1s2": "",
	} {
		if got := containerHint(dev); got != want {
			t.Errorf("containerHint(%q) = %q, want %q", dev, got, want)
		}
	}
}

func TestInspectAPFSVerifiesScopedResultAndFallsBack(t *testing.T) {
	for _, tc := range []struct {
		name  string
		first string
		calls int
	}{
		{"match", "disk3s5", 1},
		{"different volume", "disk3s6", 2},
		{"tool error", "", 2},
		{"canceled", "cancel", 1},
	} {
		t.Run(tc.name, func(t *testing.T) {
			ctx, cancel := context.WithCancel(t.Context())
			defer cancel()
			calls := 0
			var raw []byte
			env := &sys.Fake{RunFn: func(dir, name string, args ...string) ([]byte, error) {
				if name == "plutil" {
					return raw, nil
				}
				if name != "diskutil" {
					t.Fatalf("unexpected command %q", name)
				}
				calls++
				want := "apfs list -plist"
				id := "disk3s5"
				if calls == 1 {
					want += " disk3"
					id = tc.first
				}
				if strings.Join(args, " ") != want {
					t.Fatalf("arguments %q, want %q", args, want)
				}
				if id == "cancel" {
					cancel()
					return nil, ctx.Err()
				}
				if id == "" {
					return nil, os.ErrNotExist
				}
				raw = []byte(`{"Containers":[{"CapacityCeiling":400,"CapacityFree":120,"Volumes":[{"DeviceIdentifier":"` + id + `","CapacityInUse":200}]}]}`)
				return raw, nil
			}}
			b := Breakdown{Capacity: 300}
			inspectAPFS(ctx, env, &b, "disk3s5", "disk3")
			if calls != tc.calls {
				t.Fatalf("got %d calls, want %d", calls, tc.calls)
			}
			if ctx.Err() != nil {
				if b.Capacity != 300 {
					t.Fatal("lost statfs fallback")
				}
			} else if b.Capacity != 400 || b.DataUsed != 200 || b.Used != 280 {
				t.Fatalf("incorrect volume data: %+v", b)
			}
		})
	}
}
