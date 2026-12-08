package apps

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"golang.org/x/sys/unix"
)

const containerFixtureUUID = "01234567-89AB-CDEF-0123-456789ABCDEF"

func containerFixture(t *testing.T) (string, string, string, string) {
	t.Helper()
	home, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	app := catalogueBundle(t, filepath.Join(home, "Applications"), "Editor.app", "com.example.Editor")
	container := filepath.Join(home, "Library/Containers", containerFixtureUUID)
	metadata := filepath.Join(container, containerMetadataName)
	writeContainerFixture(t, metadata, "com.example.Editor")
	put(t, filepath.Join(container, "Data/Documents/keep.txt"), 512)
	return home, app, container, metadata
}

func writeContainerFixture(t *testing.T, path, identifier string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		t.Fatal(err)
	}
	data := fmt.Sprintf(`<?xml version="1.0"?><plist version="1.0"><dict><key>MCMMetadataIdentifier</key><string>%s</string><key>UnrelatedPrivateValue</key><string>dummy-private-value</string></dict></plist>`, identifier)
	if err := os.WriteFile(path, []byte(data), 0600); err != nil {
		t.Fatal(err)
	}
}

func TestContainerMetadataFindsOnlyExactIdentifierAndKeepsMetadataPrivate(t *testing.T) {
	home, app, container, metadata := containerFixture(t)
	for index, id := range []string{"com.example.EditorPro", "com.example.Editor.helper", "COM.EXAMPLE.EDITOR"} {
		writeContainerFixture(t, filepath.Join(filepath.Dir(container), fmt.Sprintf("11234567-89AB-CDEF-0123-%012d", index), containerMetadataName), id)
	}
	c := relatedCatalogue(t, filepath.Join(home, "Applications"))
	got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
	if err != nil {
		t.Fatal(err)
	}
	if !got.Complete || len(got.Locations) != 1 {
		t.Fatalf("discovery: %+v", got)
	}
	location := got.Locations[0]
	if location.Path != container || location.Relation != "container-metadata" || location.ContainerMetadata == nil || location.ContainerMetadata.Identifier != "com.example.Editor" || location.ContainerMetadata.MetadataPath != metadata || location.Uncertain || location.Shared {
		t.Fatalf("reference: %+v", location)
	}
	data, _ := json.Marshal(got)
	for _, private := range []string{"dummy-private-value", "UnrelatedPrivateValue", "keep.txt", "digest", "inode"} {
		if strings.Contains(string(data), private) {
			t.Fatalf("unexpected metadata %s", private)
		}
	}
	if err := got.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
}

func TestContainerMetadataKeepsSharedAndIncompleteCatalogues(t *testing.T) {
	for _, variant := range []string{"duplicate", "incomplete"} {
		t.Run(variant, func(t *testing.T) {
			home, app, container, _ := containerFixture(t)
			if variant == "duplicate" {
				catalogueBundle(t, filepath.Join(home, "Applications"), "Second.app", "com.example.Editor")
			} else if err := os.Mkdir(filepath.Join(home, "Applications/Broken.app"), 0700); err != nil {
				t.Fatal(err)
			}
			c := relatedCatalogue(t, filepath.Join(home, "Applications"))
			got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
			if err != nil {
				t.Fatal(err)
			}
			index := slices.IndexFunc(got.Locations, func(l RelatedLocation) bool { return l.Path == container })
			if index < 0 || (!got.Locations[index].Shared && !got.Locations[index].Uncertain) || got.Locations[index].KeptBecause == "" {
				t.Fatalf("unsafe candidate: %+v", got)
			}
			match := got.Locations[index].OtherApplication
			if variant == "duplicate" && (match == nil || filepath.Base(match.Path) != "Second.app" || match.Kind != "same-identifier") ||
				variant == "incomplete" && match != nil {
				t.Fatalf("container association: %+v", match)
			}
		})
	}
}

func TestContainerMetadataRefusesLinksSpecialFilesAndUnrecognizedIdentity(t *testing.T) {
	for _, variant := range []string{"container-link", "ancestor-link", "leaf-link", "hardlink", "fifo", "directory", "oversize", "missing", "wrong-type", "duplicate", "case-alias"} {
		t.Run(variant, func(t *testing.T) {
			home, app, container, metadata := containerFixture(t)
			switch variant {
			case "container-link", "ancestor-link":
				path := container
				if variant == "ancestor-link" {
					path = filepath.Dir(container)
				}
				if err := os.Rename(path, path+".real"); err != nil {
					t.Fatal(err)
				}
				if err := os.Symlink(path+".real", path); err != nil {
					t.Fatal(err)
				}
			case "leaf-link":
				if err := os.Rename(metadata, metadata+".real"); err != nil {
					t.Fatal(err)
				}
				if err := os.Symlink(metadata+".real", metadata); err != nil {
					t.Fatal(err)
				}
			case "hardlink":
				if err := os.Link(metadata, metadata+".other"); err != nil {
					t.Fatal(err)
				}
			case "fifo", "directory", "missing":
				if err := os.Remove(metadata); err != nil {
					t.Fatal(err)
				}
				if variant == "fifo" {
					if err := unix.Mkfifo(metadata, 0600); err != nil {
						t.Fatal(err)
					}
				}
				if variant == "directory" {
					if err := os.Mkdir(metadata, 0700); err != nil {
						t.Fatal(err)
					}
				}
			case "oversize":
				put(t, metadata, relatedMetadataMaxBytes+1)
			default:
				value := `<key>MCMMetadataIdentifier</key><integer>12</integer>`
				if variant == "duplicate" {
					value = `<key>MCMMetadataIdentifier</key><string>com.other</string><key>MCMMetadataIdentifier</key><string>com.example.Editor</string>`
				}
				if variant == "case-alias" {
					value = `<key>MCMMetadataIdentifier</key><string>com.example.Editor</string><key>mcmmetadataidentifier</key><string>other</string>`
				}
				if err := os.WriteFile(metadata, []byte(`<plist version="1.0"><dict>`+value+`</dict></plist>`), 0600); err != nil {
					t.Fatal(err)
				}
			}
			c := relatedCatalogue(t, filepath.Join(home, "Applications"))
			got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
			if err != nil {
				t.Fatal(err)
			}
			if got.Complete || len(got.Locations) != 0 || len(got.Issues) == 0 {
				t.Fatalf("unverified metadata: %+v", got)
			}
		})
	}
}

func TestContainerMetadataProofRejectsChangedContentPublicReferenceAndReplacements(t *testing.T) {
	for _, variant := range []string{"metadata", "container", "root", "public"} {
		t.Run(variant, func(t *testing.T) {
			home, app, container, metadata := containerFixture(t)
			c := relatedCatalogue(t, filepath.Join(home, "Applications"))
			got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
			if err != nil {
				t.Fatal(err)
			}
			switch variant {
			case "metadata":
				writeContainerFixture(t, metadata, "com.example.Other")
			case "public":
				got.Locations[0].ContainerMetadata.Identifier = "forged"
			default:
				path := container
				if variant == "root" {
					path = filepath.Dir(container)
				}
				if err := os.Rename(path, path+".old"); err != nil {
					t.Fatal(err)
				}
				writeContainerFixture(t, metadata, "com.example.Editor")
			}
			if err := got.Revalidate(context.Background()); err == nil {
				t.Fatalf("accepted %s", variant)
			}
		})
	}
}

func TestContainerMetadataBudgetsRemainPartialAndKeepOtherPositiveMatches(t *testing.T) {
	for _, limit := range []string{"entries", "bytes"} {
		t.Run(limit, func(t *testing.T) {
			home, app, container, _ := containerFixture(t)
			count := 4097
			if limit == "bytes" {
				count = 70
			}
			for n := 0; n < count; n++ {
				if limit == "entries" {
					if err := os.Mkdir(filepath.Join(filepath.Dir(container), fmt.Sprintf("unrelated-%04d", n)), 0700); err != nil {
						t.Fatal(err)
					}
				} else {
					path := filepath.Join(filepath.Dir(container), fmt.Sprintf("11234567-89AB-CDEF-0123-%012d", n), containerMetadataName)
					writeContainerFixture(t, path, "com.example.Editor")
					file, err := os.OpenFile(path, os.O_APPEND|os.O_WRONLY, 0)
					if err != nil {
						t.Fatal(err)
					}
					_, err = file.WriteString(strings.Repeat(" ", 63000))
					file.Close()
					if err != nil {
						t.Fatal(err)
					}
				}
			}
			preference := filepath.Join(home, "Library/Preferences/com.example.Editor.plist")
			put(t, preference, 32)
			c := relatedCatalogue(t, filepath.Join(home, "Applications"))
			got, err := DiscoverRelated(context.Background(), home, relatedBundle(t, c, app), c)
			if err != nil {
				t.Fatal(err)
			}
			if got.Complete || len(got.Issues) == 0 || !slices.ContainsFunc(got.Locations, func(l RelatedLocation) bool { return l.Path == preference }) {
				t.Fatalf("lost partial/positive result: %+v", got)
			}
		})
	}
}

func TestContainerMetadataUsesBoundHomeAndCancellation(t *testing.T) {
	home, app, container, _ := containerFixture(t)
	alias := filepath.Join(t.TempDir(), "Home")
	if err := os.Symlink(home, alias); err != nil {
		t.Fatal(err)
	}
	c := relatedCatalogue(t, filepath.Join(home, "Applications"))
	got, err := DiscoverRelated(context.Background(), alias, relatedBundle(t, c, app), c)
	if err != nil {
		t.Fatal(err)
	}
	expected := filepath.Join(alias, "Library/Containers", filepath.Base(container))
	if len(got.Locations) != 1 || got.Locations[0].Path != expected || got.Locations[0].ContainerMetadata.MetadataPath != filepath.Join(expected, containerMetadataName) {
		t.Fatalf("alias reference: %+v", got)
	}
	if err := got.Revalidate(context.Background()); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := DiscoverRelated(ctx, home, relatedBundle(t, c, app), c); err != context.Canceled {
		t.Fatalf("cancel: %v", err)
	}
}
