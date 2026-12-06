package volume

import "testing"

func TestMountAccessUsesMostSpecificMountAndFirmlinkAliases(t *testing.T) {
	links := Firmlinks{dataRoot: "/System/Volumes/Data", targets: []string{"Volumes"}}
	access := newMountAccess(links, []mount{
		{on: "/", rdonly: true},
		{on: "/Volumes/Archive", rdonly: true},
		{on: "/System/Volumes/Data/Volumes/Archive/Writable", hide: true},
		{on: "/Volumes/Archive/Writable/Media", rdonly: true, hide: true},
	})
	for _, tc := range []struct {
		path string
		want bool
	}{
		{"/Volumes/Archive", true},
		{"/Volumes/Archive/project.pdf", true},
		{"/System/Volumes/Data/Volumes/Archive/project.pdf", true},
		{"/Volumes/Archive/Writable", false},
		{"/Volumes/Archive/Writable/project.pdf", false},
		{"/Volumes/Archive/Writable/Media/project.pdf", true},
		{"/Volumes/Archive/Writable Backup/project.pdf", true},
		{"/Volumes/Archive Backup/project.pdf", false},
		{"/Users/example/Documents/file", false},
		{"/", false},
	} {
		if got := access.ReadOnly(tc.path); got != tc.want {
			t.Errorf("ReadOnly(%q) = %v, want %v", tc.path, got, tc.want)
		}
	}
	if (MountAccess{}).ReadOnly("/Volumes/Archive") {
		t.Fatal("an unavailable mount snapshot must not claim protection")
	}
}
