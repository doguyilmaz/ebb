//go:build darwin && cgo

package apps

import (
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"syscall"
	"testing"
)

func signedFixture(t testing.TB, home string, groups []string) string {
	t.Helper()
	path := catalogueBundle(t, filepath.Join(home, "Applications"), "Owned.app", "org.example.Owned")
	executable := filepath.Join(path, "Contents/MacOS/Example")
	if err := os.MkdirAll(filepath.Dir(executable), 0700); err != nil {
		t.Fatal(err)
	}
	bytes, err := os.ReadFile("/usr/bin/true")
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(executable, bytes, 0700); err != nil {
		t.Fatal(err)
	}
	signFixture(t, home, path, groups)
	return path
}

func signFixture(t testing.TB, home, path string, groups []string) {
	t.Helper()
	var entries strings.Builder
	for _, group := range groups {
		entries.WriteString("<string>" + group + "</string>")
	}
	data := `<?xml version="1.0"?><plist version="1.0"><dict><key>com.apple.security.application-groups</key><array>` + entries.String() + `</array></dict></plist>`
	file := filepath.Join(home, "owned-entitlements.plist")
	if err := os.WriteFile(file, []byte(data), 0600); err != nil {
		t.Fatal(err)
	}
	command := exec.Command("/usr/bin/codesign", "--force", "--sign", "-", "--timestamp=none", "--entitlements", file, path)
	if output, err := command.CombinedOutput(); err != nil {
		t.Fatalf("owned fixture signing: %v %s", err, output)
	}
}

func TestNativeSignatureReadsAdHocGroupsAndKeepsUnrelatedGroupLocations(t *testing.T) {
	home := t.TempDir()
	groups := []string{"group.org.example.suite", "ABCDE12345.shared.workspace"}
	path := signedFixture(t, home, groups)
	for _, group := range groups {
		for _, dir := range []string{"Group Containers", "Application Scripts"} {
			put(t, filepath.Join(home, "Library", dir, group, "keep"), 512)
		}
	}
	untouched := filepath.Join(home, "Library/Group Containers/group.org.someoneelse")
	put(t, filepath.Join(untouched, "keep"), 512)
	catalogue := relatedCatalogue(t, filepath.Join(home, "Applications"))
	bundle := relatedBundle(t, catalogue, path)
	signature, err := readAppSignature(context.Background(), bundle)
	if err != nil || signature.State != "recorded" || !signature.AdHoc || !signature.MetadataChecked || !signature.Complete || signature.Identifier != "org.example.Owned" || len(signature.CodeHash) == 0 || !slices.Contains(signature.Groups, groups[0]) {
		t.Fatalf("native signature: %+v %v", signature, err)
	}
	related, err := DiscoverRelated(context.Background(), home, bundle, catalogue)
	if err != nil || len(related.Locations) != 4 {
		t.Fatalf("declared group locations: %+v %v", related, err)
	}
	for _, location := range related.Locations {
		if !location.Shared || location.Relation != "entitlement" || location.KeptBecause == "" || location.Path == untouched {
			t.Fatalf("group became exclusive ownership: %+v", location)
		}
	}
	inspection, err := InspectApplication(context.Background(), InspectionOptions{Home: home}, bundle, catalogue, nil)
	if err != nil {
		t.Fatal(err)
	}
	report := inspection.Summary()
	if report.Signature == nil || len(report.Signature.Groups) != 2 {
		t.Fatalf("signing details missing from report: %+v", report)
	}
	for _, location := range report.Locations {
		if location.Role == "data" {
			if location.State != "kept" || location.Bytes != nil {
				t.Fatalf("shared data was measured for removal: %+v", location)
			}
			if _, _, err := inspection.Selection([]string{location.Path}); err == nil {
				t.Fatal("shared group became deletion authority")
			}
		}
	}
	report.Signature.Groups[0] = "group.forged.changed"
	if inspection.Summary().Signature.Groups[0] == "group.forged.changed" {
		t.Fatal("report mutation changed private signing proof")
	}
	if _, err := os.Stat(filepath.Join(home, "Library/Group Containers/group.forged.changed")); !os.IsNotExist(err) {
		t.Fatal("metadata read created a group container")
	}
	if err := related.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
}

func TestChangedSignatureRetiresRelatedProofWithoutCreatingMissingGroupFolders(t *testing.T) {
	home := t.TempDir()
	path := signedFixture(t, home, []string{"group.org.example.first"})
	catalogue := relatedCatalogue(t, filepath.Join(home, "Applications"))
	bundle := relatedBundle(t, catalogue, path)
	related, err := DiscoverRelated(context.Background(), home, bundle, catalogue)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(home, "Library/Group Containers")); !os.IsNotExist(err) {
		t.Fatal("discovery created missing containers")
	}
	signFixture(t, home, path, []string{"group.org.example.second"})
	if err := related.Revalidate(context.Background()); err == nil {
		t.Fatal("changed signing metadata reused the prior proof")
	}
}

func TestUnsignedMalformedAliasedAndFIFOExecutablesHaveHonestMetadataStates(t *testing.T) {
	home := t.TempDir()
	path := signedFixture(t, home, []string{"group.org.example.suite"})
	exe := filepath.Join(path, "Contents/MacOS/Example")
	if output, err := exec.Command("/usr/bin/codesign", "--remove-signature", path).CombinedOutput(); err != nil {
		t.Fatalf("owned fixture unsign: %v %s", err, output)
	}
	bundle, err := ReadBundle(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	value, err := readAppSignature(context.Background(), bundle)
	if err != nil || value.State != "unsigned" || len(value.Groups) != 0 {
		t.Fatalf("unsigned metadata: %+v %v", value, err)
	}
	if err := os.Remove(exe); err != nil {
		t.Fatal(err)
	}
	if err := syscall.Mkfifo(exe, 0600); err != nil {
		t.Fatal(err)
	}
	bundle, err = ReadBundle(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	value, err = readAppSignature(context.Background(), bundle)
	if err != nil || value.State != "unavailable" {
		t.Fatalf("FIFO metadata must not block: %+v %v", value, err)
	}
	if err := os.Remove(exe); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink("/usr/bin/true", exe); err != nil {
		t.Fatal(err)
	}
	value, err = readAppSignature(context.Background(), bundle)
	if err != nil || value.State != "unavailable" {
		t.Fatalf("external executable alias: %+v %v", value, err)
	}
	if err := os.Remove(exe); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(exe, []byte("not Mach-O"), 0700); err != nil {
		t.Fatal(err)
	}
	value, err = readAppSignature(context.Background(), bundle)
	if err != nil || value.State == "recorded" || len(value.Groups) != 0 {
		t.Fatalf("malformed executable: %+v %v", value, err)
	}
}

func BenchmarkNativeSignatureMetadata(b *testing.B) {
	path := signedFixture(b, b.TempDir(), []string{"group.org.example.suite"})
	bundle, err := ReadBundle(context.Background(), path)
	if err != nil {
		b.Fatal(err)
	}
	b.ReportAllocs()
	b.ResetTimer()
	for range b.N {
		value, err := readAppSignature(context.Background(), bundle)
		if err != nil || value.State != "recorded" {
			b.Fatalf("signature metadata: %+v %v", value, err)
		}
	}
}
