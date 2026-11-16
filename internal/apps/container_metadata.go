package apps

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/xml"
	"errors"
	"io"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"

	"github.com/doguyilmaz/ebb/internal/plist"
	"github.com/doguyilmaz/ebb/internal/walk"
)

const containerMetadataName = ".com.apple.containermanagerd.metadata.plist"

// ContainerMetadataReference is an observed association, not exclusive ownership.
// It exposes no contents of the container or unrelated property-list values.
type ContainerMetadataReference struct {
	Identifier   string `json:"identifier"`
	MetadataPath string `json:"metadataPath"`
}

type containerMetadataProof struct {
	container, metadata walk.InspectionLocation
	digest              [32]byte
}

func (p containerMetadataProof) revalidate(ctx context.Context) error {
	if err := p.container.Revalidate(ctx); err != nil {
		return err
	}
	return p.metadata.Revalidate(ctx)
}

func containerIdentifier(ctx context.Context, data []byte) (string, error) {
	// Foundation supports binary metadata without a subprocess. For XML, also
	// reject duplicate/case-alias identifier keys before dictionary decoding.
	if !bytes.HasPrefix(data, []byte("bplist00")) {
		d := xml.NewDecoder(bytes.NewReader(data))
		depth, found := 0, false
		for {
			token, err := d.Token()
			if errors.Is(err, io.EOF) {
				break
			}
			if err != nil {
				return "", err
			}
			switch value := token.(type) {
			case xml.StartElement:
				depth++
				if depth == 3 && value.Name.Local == "key" {
					var key string
					if err := d.DecodeElement(&key, &value); err != nil {
						return "", err
					}
					depth--
					if strings.EqualFold(key, "MCMMetadataIdentifier") {
						if key != "MCMMetadataIdentifier" || found {
							return "", errors.New("ambiguous container identifier")
						}
						found = true
					}
				}
			case xml.EndElement:
				depth--
			}
		}
	}
	fields, err := plist.StringsData(ctx, data, "MCMMetadataIdentifier")
	if err != nil {
		return "", err
	}
	identifier := fields["MCMMetadataIdentifier"]
	if identifier == "" || len(identifier) > 255 {
		return "", errors.New("container identifier is missing or oversized")
	}
	return identifier, nil
}

func discoverContainerMetadata(parent context.Context, out *RelatedCandidates, catalogue Catalogue, seen map[string]bool, retained *int, issue func(string, string)) error {
	ctx, cancel := context.WithTimeout(parent, 2*time.Second)
	defer cancel()
	display := filepath.Join(out.home, "Library", "Containers")
	physical := filepath.Join(out.resolvedHome, "Library", "Containers")
	directory, rootProof, err := openRelatedObject(ctx, physical, true)
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		issue(display, "Container metadata could not be checked without following linked or unavailable data.")
		return parent.Err()
	}
	names, readErr := directory.Readdirnames(4097)
	directory.Close()
	if readErr != nil && !errors.Is(readErr, io.EOF) {
		issue(display, "Container metadata discovery was only partly read.")
	}
	if len(names) > 4096 {
		names = names[:4096]
		issue(display, "Container discovery exceeded its 4096-entry check limit.")
	}
	if err := rootProof.Revalidate(ctx); err != nil {
		issue(display, "The container folder could not be verified during discovery.")
		return parent.Err()
	}
	slices.Sort(names)
	remainingBytes := int64(4 << 20)
	var proofBytes uint64
	for _, name := range names {
		if ctx.Err() != nil {
			break
		}
		// Only UUID-named immediate containers need this adapter. Named containers
		// retain the existing identifier rules; group containers are never scanned.
		if len(name) != 36 || !standardHostID(strings.ToLower(name)) {
			continue
		}
		path := filepath.Join(display, name)
		if seen[path] {
			continue
		}
		file, container, err := openRelatedObject(ctx, filepath.Join(physical, name), true)
		if err != nil {
			issue(path, "This UUID container is linked, unavailable or not downloaded and stays kept.")
			continue
		}
		file.Close()
		metadataPath := filepath.Join(path, containerMetadataName)
		data, metadata, err := readRelatedMetadata(ctx, filepath.Join(physical, name, containerMetadataName), &remainingBytes)
		if err != nil {
			issue(path, "This container’s metadata could not be checked. No ownership was inferred from its folder name.")
			if errors.Is(err, errRelatedBudget) {
				issue(display, "Container metadata reached its read budget.")
				break
			}
			continue
		}
		identifier, err := containerIdentifier(ctx, data)
		if err != nil {
			issue(path, "This container has missing or unsupported identity metadata and stays kept.")
			continue
		}
		if identifier != out.bundle.BundleID {
			continue
		}
		if len(out.Locations) >= 512 || *retained+len(path)+len(metadataPath)+len(identifier) > 1<<20 {
			issue(display, "App-data discovery reached its result budget.")
			break
		}
		location := RelatedLocation{Path: path, Relation: "container-metadata", ContainerMetadata: &ContainerMetadataReference{Identifier: identifier, MetadataPath: metadataPath}, Uncertain: !catalogue.Complete || out.absent != nil}
		for _, sibling := range catalogue.Bundles {
			if sibling.stamp.directory.device == out.bundle.stamp.directory.device && sibling.stamp.directory.inode == out.bundle.stamp.directory.inode {
				continue
			}
			if strings.EqualFold(sibling.BundleID, identifier) {
				location.Shared = true
				break
			}
		}
		switch {
		case location.Shared:
			location.KeptBecause = "Another installed copy has this app identifier. Its container may be shared and stays kept."
		case out.absent != nil:
			location.KeptBecause = "This metadata matches the app’s historical identifier. Current ownership is unconfirmed; this container stays kept."
		case !catalogue.Complete:
			location.KeptBecause = "The app catalogue is incomplete; another installation may use this container."
		}
		record := containerMetadataProof{container: container, metadata: metadata, digest: sha256.Sum256(data)}
		if err := record.revalidate(ctx); err != nil {
			if ctx.Err() != nil {
				break
			}
			issue(path, "This container or its metadata could not be revalidated and stays kept.")
			continue
		}
		charge := container.RetainedBytes() + metadata.RetainedBytes()
		if proofBytes+charge > 8<<20 {
			issue(display, "Container discovery reached its retained-evidence budget.")
			break
		}
		proofBytes += charge
		*retained += len(path) + len(metadataPath) + len(identifier)
		seen[path] = true
		out.Locations = append(out.Locations, location)
		out.containers = append(out.containers, record)
	}
	if parent.Err() != nil {
		return parent.Err()
	}
	if ctx.Err() != nil {
		issue(display, "Container discovery reached its time budget.")
	} else if err := rootProof.Revalidate(ctx); err != nil {
		issue(display, "The container folder could not be verified during discovery.")
	}
	return nil
}
