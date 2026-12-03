package apps

import (
	"context"
	"os"
	"path/filepath"
	"testing"
)

func TestRecentDocumentsInspectionOnlyReviewsExactFileAndRejectsChanges(t *testing.T) {
	home := t.TempDir()
	applications := filepath.Join(home, "Applications")
	app := catalogueBundle(t, applications, "Editor.app", "com.example.Editor")
	root := filepath.Join(home, "Library", recentDocumentsDirectory)
	owned := filepath.Join(root, "com.example.Editor.sfl3")
	unrelated := filepath.Join(root, "com.example.Editor.helper.sfl3")
	put(t, owned, 512)
	put(t, unrelated, 512)
	c := relatedCatalogue(t, applications)
	inspection, err := InspectApplication(context.Background(), InspectionOptions{Home: home, Threads: 1}, relatedBundle(t, c, app), c, nil)
	if err != nil {
		t.Fatal(err)
	}
	selected, scopes, err := inspection.Selection([]string{owned})
	if err != nil || len(scopes) != 1 || len(selected.Leftovers) != 1 || selected.Leftovers[0].Path != owned {
		t.Fatalf("exact selection: %+v %d %v", selected, len(scopes), err)
	}
	for _, path := range []string{root, filepath.Dir(root), unrelated} {
		if _, _, err := inspection.Selection([]string{path}); err == nil {
			t.Fatalf("unreviewed history scope admitted: %s", path)
		}
	}
	_, _, proof, err := inspection.ReviewSelection([]string{owned})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := proof.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(owned, []byte("changed list"), 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := proof.Refresh(context.Background()); err == nil {
		t.Fatal("changed list retained review authority")
	}
}
