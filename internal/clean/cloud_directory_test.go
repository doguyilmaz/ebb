package clean

import "testing"

func TestDirectoryCloudHintsMatchFullPathChecks(t *testing.T) {
	home := "/Users/José"
	locations := KnownCloudLocations(home)
	parents := []string{
		"/", "/System/Volumes", dataVolume, home, home + "/Library", home + "/Desktop",
		home + "/Dropbox", "/Users/JOSE\u0301/DROPBOX", dataVolume + home + "/Library/CloudStorage",
	}
	for _, dir := range parents {
		scoped := locations.ForDirectory(dir)
		for _, path := range []string{
			dir + "/Dropbox", dir + "/x", dir + "/File-\xff", dir + "/CloudStorage/Drive/İstanbul",
			dir + "/CloudStorage-old/file", home + "/MEGA/東京", home + "/Desktop/fallback",
			dataVolume + home + "/Dropbox/Outside", dir + "-other/file",
		} {
			if got, want := scoped.Contains(path), locations.Contains(path); got != want {
				t.Errorf("directory %q, path %q: protected = %v, want %v", dir, path, got, want)
			}
		}
		if got := scoped.ForDirectory(home).Contains(home + "/OneDrive/project"); !got {
			t.Errorf("rescoping %q lost a protected child", dir)
		}
	}
}
