package apps

import (
	"context"
	"encoding/hex"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"
)

func TestMetadataRevisionDetectsSameVersionReplacementAndDoesNotGrantProof(t *testing.T) {
	root := t.TempDir()
	catalogueBundle(t, root, "Studio.app", "org.example.Studio")
	path := filepath.Join(root, "Studio.app")
	first, err := ReadBundle(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	source := CatalogueSource{Directories: []string{root}}
	catalogue, err := source.Read(context.Background())
	if err != nil || len(catalogue.Revision) != 64 {
		t.Fatalf("catalogue observation: %q %v", catalogue.Revision, err)
	}
	stableCatalogue, err := source.Read(context.Background())
	if err != nil || stableCatalogue.Revision != catalogue.Revision {
		t.Fatalf("stable catalogue revision: %v", err)
	}
	tamperedCatalogue := catalogue
	tamperedCatalogue.Revision = "changed-public-hint"
	if tamperedCatalogue.Proof().Complete() {
		t.Fatal("tampered public catalogue hint was accepted")
	}
	decoded, err := hex.DecodeString(first.MetadataRevision)
	if err != nil || len(decoded) != 32 {
		t.Fatalf("opaque metadata revision: %q %v", first.MetadataRevision, err)
	}
	unchanged, err := ReadBundle(context.Background(), path)
	if err != nil || unchanged.MetadataRevision != first.MetadataRevision {
		t.Fatalf("stable read: %v", err)
	}
	info, err := os.ReadFile(filepath.Join(path, "Contents", "Info.plist"))
	if err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(path, path+".previous"); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(filepath.Join(path, "Contents"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(path, "Contents", "Info.plist"), info, 0o644); err != nil {
		t.Fatal(err)
	}
	replaced, err := ReadBundle(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	if replaced.MetadataRevision == first.MetadataRevision {
		t.Fatal("same-name/version replacement retained the old observation")
	}
	updatedCatalogue, err := source.Read(context.Background())
	if err != nil || updatedCatalogue.Revision == catalogue.Revision {
		t.Fatalf("same-version reinstall retained catalogue revision: %v", err)
	}
	a, b := first, replaced
	a.MetadataRevision, b.MetadataRevision = "", ""
	a.stamp, b.stamp = bundleStamp{}, bundleStamp{}
	if a != b {
		t.Fatal("fixture public identity/version metadata should be unchanged")
	}
	data, err := json.Marshal(replaced)
	if err != nil {
		t.Fatal(err)
	}
	var fromUI Bundle
	if err := json.Unmarshal(data, &fromUI); err != nil {
		t.Fatal(err)
	}
	if fromUI.MetadataRevision != replaced.MetadataRevision {
		t.Fatal("revision did not reach the public payload")
	}
	if err := fromUI.Revalidate(context.Background()); err == nil {
		t.Fatal("public revision became private read authority")
	}
	tampered := replaced
	tampered.MetadataRevision = first.MetadataRevision
	if err := tampered.Revalidate(context.Background()); err == nil {
		t.Fatal("altered public observation was accepted")
	}
}
