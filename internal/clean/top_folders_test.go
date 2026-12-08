package clean

import "testing"

func TestTopFoldersCoverOnlyDirectChildrenOfGuardedParents(t *testing.T) {
	tops := Guard{Home: "/Users/sample"}.TopFolders()
	for path, want := range map[string]bool{
		"/Users/sample/Pictures":                    true,
		"/Users/Sample/pictures":                    true,
		"/System/Volumes/Data/Users/sample/Desktop": true,
		"/Volumes/Backup":                           true,
		"/Users/sample/Pictures/Trip":               false,
		"/Volumes/Backup/Archive":                   false,
		"/Users/sample":                             true,
	} {
		if got := tops.ContainsFolder(path); got != want {
			t.Errorf("ContainsFolder(%q) = %v, want %v", path, got, want)
		}
	}
}
