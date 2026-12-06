package apps

import (
	"bytes"
	"context"
	"os"
	"path/filepath"
	"testing"
)

func TestInspectionMetadataFileUsesTheVerifiedDirectory(t *testing.T) {
	ctx := context.Background()
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	folderPath := filepath.Join(root, "LaunchAgents")
	if err := os.Mkdir(folderPath, 0700); err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(folderPath, "worker.plist")
	data := []byte("<plist><dict/></plist>")
	if err := os.WriteFile(path, data, 0600); err != nil {
		t.Fatal(err)
	}
	folder, proof, err := openRelatedObject(ctx, folderPath, true)
	if err != nil {
		t.Fatal(err)
	}
	defer folder.Close()
	budget := int64(len(data))
	got, err := readRelatedMetadataAt(ctx, folder, proof.Device(), path, &budget)
	if err != nil || !bytes.Equal(got, data) || budget != 0 {
		t.Fatalf("metadata=%q budget=%d err=%v", got, budget, err)
	}
	if got, err := readRelatedMetadataAt(ctx, folder, proof.Device(), path, &budget); err != errRelatedBudget || got != nil {
		t.Fatalf("over-budget read returned %q, %v", got, err)
	}

	link := filepath.Join(folderPath, "linked.plist")
	if err := os.Symlink(path, link); err != nil {
		t.Fatal(err)
	}
	budget = 4096
	if got, err := readRelatedMetadataAt(ctx, folder, proof.Device(), link, &budget); err == nil || got != nil || budget != 4096 {
		t.Fatalf("a link supplied metadata: %q, %v", got, err)
	}

	old := filepath.Join(root, "Previous")
	if err := os.Rename(folderPath, old); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(folderPath, 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, data, 0600); err != nil {
		t.Fatal(err)
	}
	if got, err := readRelatedMetadataAt(ctx, folder, proof.Device(), path, &budget); err == nil || got != nil {
		t.Fatalf("a same-byte replacement supplied metadata: %q, %v", got, err)
	}
	if err := proof.Revalidate(ctx); err == nil {
		t.Fatal("the retired directory still validates")
	}
}
