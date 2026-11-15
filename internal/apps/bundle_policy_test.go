package apps

import (
	"context"
	"os"
	"testing"
)

func TestBundleSystemProtectionIsDistinctFromApplePublisher(t *testing.T) {
	path := catalogueBundle(t, t.TempDir(), "Developer.app", "com.apple.exampleDeveloper")
	b, err := ReadBundle(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	if !b.Apple || b.SystemProtected {
		t.Fatalf("downloaded metadata policy: %+v", b)
	}
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	for _, system := range []string{"/System/Applications/Example.app", "/System/Volumes/Data/System/Applications/Example.app", "/System/Volumes/Databases/Example.app", "/System/Volumes/DataBackup/Example.app", "/Library/Apple/Example.app", "/usr/share/Example.app"} {
		if !systemProtectedBundle(system, system, info) {
			t.Fatalf("unprotected system path %s", system)
		}
	}
	if !systemProtectedBundle("/Applications/Developer.app", "/System/Library/Example.app", info) {
		t.Fatal("resolved system alias was not protected")
	}
	if systemProtectedBundle("/System/Volumes/Data/Applications/Developer.app", "/System/Volumes/Data/Applications/Developer.app", info) {
		t.Fatal("downloaded data-volume app was classified as built-in")
	}
}
