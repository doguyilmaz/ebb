//go:build darwin && cgo

package apps

import (
	"context"
	"encoding/base64"
	"os"
	"path/filepath"
	"testing"
)

func TestContainerInspectionBindsExactTargetAndMetadataAcrossRefresh(t *testing.T) {
	home, app, container, metadata := containerFixture(t)
	c := relatedCatalogue(t, filepath.Join(home, "Applications"))
	inspection, err := InspectApplication(context.Background(), InspectionOptions{Home: home, Threads: 1}, relatedBundle(t, c, app), c, nil)
	if err != nil {
		t.Fatal(err)
	}
	selected, scopes, err := inspection.Selection([]string{container})
	if err != nil || len(scopes) != 1 || len(selected.Leftovers) != 1 || selected.Leftovers[0].Path != container {
		t.Fatalf("exact container selection: %+v %v", selected, err)
	}
	for _, path := range []string{filepath.Dir(container), metadata, filepath.Join(container, "Data"), container + ".sibling"} {
		if _, _, err := inspection.Selection([]string{path}); err == nil {
			t.Fatalf("expanded authority %s", path)
		}
	}
	for _, location := range inspection.Summary().Locations {
		if location.ContainerMetadata != nil {
			location.ContainerMetadata.Identifier = "forged"
		}
	}
	if err := inspection.Revalidate(context.Background()); err != nil {
		t.Fatal("public summary changed proof", err)
	}
	_, _, proof, err := inspection.ReviewSelection([]string{container})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := proof.Refresh(context.Background()); err != nil {
		t.Fatal(err)
	}
	writeContainerFixture(t, metadata, "com.example.Other")
	if _, err := proof.Refresh(context.Background()); err == nil {
		t.Fatal("changed metadata retained review")
	}
	if _, err := os.Stat(filepath.Join(container, "Data/Documents/keep.txt")); err != nil {
		t.Fatal("data changed", err)
	}
}

func TestAbsentContainerMetadataIsHistoricalAndNeverEligible(t *testing.T) {
	env, observation, _, _ := absentFixture(t)
	container := filepath.Join(env.Home(), "Library/Containers", containerFixtureUUID)
	writeContainerFixture(t, filepath.Join(container, containerMetadataName), "org.example.Studio")
	absent, catalogue, err := observation.VerifyAbsent(context.Background(), env)
	if err != nil {
		t.Fatal(err)
	}
	inspection, err := InspectAbsentApplication(context.Background(), InspectionOptions{Home: env.Home(), Threads: 1}, absent, catalogue, nil)
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, location := range inspection.Summary().Locations {
		if location.Path == container {
			found = true
			if location.State != "kept" || !location.Uncertain || location.Bytes != nil || location.ContainerMetadata == nil {
				t.Fatalf("historical container: %+v", location)
			}
		}
	}
	if !found {
		t.Fatal("lost historical metadata association")
	}
	if _, _, err := inspection.Selection([]string{container}); err == nil {
		t.Fatal("historical identity gave removal authority")
	}
}

func TestContainerMetadataReadsNativeBinaryPlistsWithoutATool(t *testing.T) {
	data, err := base64.StdEncoding.DecodeString("YnBsaXN0MDDSAQIDBF8QFU1DTU1ldGFkYXRhSWRlbnRpZmllcl8QD01DTU1ldGFkYXRhSW5mb18QEmNvbS5leGFtcGxlLkVkaXRvctEFBldQcml2YXRlXG5vdCByZXRhaW5lZAgNJTdMT1cAAAAAAAABAQAAAAAAAAAHAAAAAAAAAAAAAAAAAAAAZA==")
	if err != nil {
		t.Fatal(err)
	}
	id, err := containerIdentifier(context.Background(), data)
	if err != nil || id != "com.example.Editor" {
		t.Fatalf("native binary metadata: %q %v", id, err)
	}
}
