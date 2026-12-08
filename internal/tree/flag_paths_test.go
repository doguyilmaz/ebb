package tree

import "testing"

func TestFolderPathsWithFlagOnlyIncludesAttachedFlaggedFolders(t *testing.T) {
	tr := New("/scan")
	tr.Write(func(w *Writer) {
		outer := w.AddDir(tr.Root(), []byte("outer"), 0, 0)
		w.AddDir(outer, []byte("synced"), 0, FlagSyncRoot)
		removed := w.AddDir(tr.Root(), []byte("removed"), 0, 0)
		w.AddDir(removed, []byte("old-provider"), 0, FlagSyncRoot)
		w.Remove(removed)
	})
	got := tr.FolderPathsWithFlag(FlagSyncRoot)
	if len(got) != 1 || got[0] != "/scan/outer/synced" {
		t.Fatalf("attached sync roots: %v", got)
	}
}
