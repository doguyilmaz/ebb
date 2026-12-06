package apps

import (
	"context"
	"crypto/sha256"
	"errors"
	"io"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"

	"github.com/doguyilmaz/ebb/internal/walk"
)

// NativeHostReference describes a browser connection, not exclusive ownership.
// Removal authority stays in the private inspection and exact-file proof.
type NativeHostReference struct {
	Browser    string `json:"browser"`
	Program    string `json:"program"`
	Scope      string `json:"scope,omitempty"`
	Historical bool   `json:"historical,omitempty"`
}

type nativeHostProof struct {
	manifest, program walk.InspectionLocation
	digest            [32]byte
	hasProgram        bool
}

func (p nativeHostProof) revalidate(ctx context.Context) error {
	if err := p.manifest.Revalidate(ctx); err != nil {
		return err
	}
	if p.hasProgram {
		return p.program.Revalidate(ctx)
	}
	return nil
}

// Default per-user paths are relative to the home. System paths are relative
// to the host's enabled Library root. Browser profiles are never enumerated.
var nativeHostRegistries = []struct {
	browser, relative string
	system            bool
}{
	{"Google Chrome", "Library/Application Support/Google/Chrome/NativeMessagingHosts", false},
	{"Chrome for Testing", "Library/Application Support/Google/ChromeForTesting/NativeMessagingHosts", false},
	{"Chromium", "Library/Application Support/Chromium/NativeMessagingHosts", false},
	{"Firefox", "Library/Application Support/Mozilla/NativeMessagingHosts", false},
	{"Microsoft Edge", "Library/Application Support/Microsoft Edge/NativeMessagingHosts", false},
	{"Microsoft Edge Beta", "Library/Application Support/Microsoft Edge Beta/NativeMessagingHosts", false},
	{"Microsoft Edge Dev", "Library/Application Support/Microsoft Edge Dev/NativeMessagingHosts", false},
	{"Microsoft Edge Canary", "Library/Application Support/Microsoft Edge Canary/NativeMessagingHosts", false},
	{"Chrome Beta", "Library/Application Support/Google/Chrome Beta/NativeMessagingHosts", false},
	{"Chrome Dev", "Library/Application Support/Google/Chrome Dev/NativeMessagingHosts", false},
	{"Chrome Canary", "Library/Application Support/Google/Chrome Canary/NativeMessagingHosts", false},
	{"Brave", "Library/Application Support/BraveSoftware/Brave-Browser/NativeMessagingHosts", false},
	{"Brave Beta", "Library/Application Support/BraveSoftware/Brave-Browser-Beta/NativeMessagingHosts", false},
	{"Brave Nightly", "Library/Application Support/BraveSoftware/Brave-Browser-Nightly/NativeMessagingHosts", false},
	{"Vivaldi", "Library/Application Support/Vivaldi/NativeMessagingHosts", false},
	{"Google Chrome", "Google/Chrome/NativeMessagingHosts", true},
	{"Chrome for Testing", "Google/ChromeForTesting/NativeMessagingHosts", true},
	{"Chromium", "Application Support/Chromium/NativeMessagingHosts", true},
	{"Firefox", "Application Support/Mozilla/NativeMessagingHosts", true},
	{"Microsoft Edge", "Microsoft/Edge/NativeMessagingHosts", true},
}

func discoverNativeHosts(parent context.Context, out *RelatedCandidates, catalogue Catalogue, seen map[string]bool, retained *int, issue func(string, string)) error {
	ctx, cancel := context.WithTimeout(parent, 2*time.Second)
	defer cancel()
	remainingBytes := int64(4 << 20)
	var retainedProofBytes uint64
	historical := out.absent != nil
	for _, registry := range nativeHostRegistries {
		displayRoot, physicalRoot := out.home, out.resolvedHome
		if registry.system {
			if out.systemBrowserLibrary == "" {
				continue
			}
			displayRoot, physicalRoot = out.systemBrowserLibrary, out.systemBrowserLibrary
		}
		display := filepath.Join(displayRoot, registry.relative)
		if err := ctx.Err(); err != nil {
			if parent.Err() != nil {
				return parent.Err()
			}
			issue(display, "Browser registration discovery reached its time budget.")
			break
		}
		physical := filepath.Join(physicalRoot, registry.relative)
		directory, proof, err := openRelatedObject(ctx, physical, true)
		if errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil {
			issue(display, "This browser’s registrations could not be checked without following linked or unavailable data.")
			continue
		}
		names, readErr := directory.Readdirnames(257)
		directory.Close()
		if readErr != nil && !errors.Is(readErr, io.EOF) {
			issue(display, "This browser’s registrations were only partly read.")
		}
		if len(names) > 256 {
			names = names[:256]
			issue(display, "This browser’s registrations exceeded the 256-entry check limit.")
		}
		if err := proof.Revalidate(ctx); err != nil {
			issue(display, "This browser’s registration folder changed during the check.")
			continue
		}
		slices.Sort(names)
		for _, name := range names {
			if err := ctx.Err(); err != nil {
				break
			}
			if filepath.Ext(name) != ".json" {
				continue
			}
			path := filepath.Join(display, name)
			data, manifest, err := readRelatedMetadata(ctx, filepath.Join(physical, name), &remainingBytes)
			if err != nil {
				issue(path, "This browser registration could not be safely read and stays kept.")
				if errors.Is(err, errRelatedBudget) {
					return parent.Err()
				}
				continue
			}
			program, err := nativeHostProgram(data)
			if err != nil {
				issue(path, "This browser registration has an unsupported or ambiguous format and stays kept.")
				continue
			}
			relative, ok := relatedProgramPath(out.bundle, program)
			if !ok {
				continue
			}
			if seen[path] {
				continue
			}
			cost := len(path) + len(program)
			if len(out.Locations) >= 512 || *retained+cost > 1<<20 {
				issue(display, "App-data discovery reached its result budget.")
				return parent.Err()
			}
			reference := &NativeHostReference{Browser: registry.browser, Program: program, Historical: historical}
			location := RelatedLocation{Path: path, Relation: "native-host", NativeHost: reference,
				Shared: registry.system, Uncertain: historical || !catalogue.Complete}
			if registry.system {
				reference.Scope = "system"
				location.KeptBecause = "This registration is shared across users and stays outside app removal."
			} else if historical {
				location.KeptBecause = "This registration points into the app’s earlier location. Its current ownership is unverified."
			}
			record := nativeHostProof{manifest: manifest, digest: sha256.Sum256(data)}
			physicalProgram := filepath.Join(out.bundle.stamp.resolved, relative)
			if !historical {
				target, targetProof, targetErr := openRelatedObject(ctx, physicalProgram, false)
				if targetErr == nil {
					target.Close()
					record.program, record.hasProgram = targetProof, true
				} else {
					location.Uncertain = true
					if !registry.system {
						location.KeptBecause = "The registration points inside this app, but its program could not be verified. This connection stays kept."
					}
				}
			}
			for _, sibling := range catalogue.Bundles {
				if sameBundleDirectory(sibling, out.bundle) {
					continue
				}
				kind := ""
				switch {
				case strings.EqualFold(sibling.BundleID, out.bundle.BundleID):
					kind = "same-identifier"
				case relatedWithin(physicalProgram, sibling.stamp.resolved):
					kind = "program-location"
				}
				if kind == "" {
					continue
				}
				out.recordSharedMatch(&location, applicationMatch(sibling, kind))
				if !registry.system && !historical {
					location.KeptBecause = "Another installed app may use this browser connection. It stays kept."
				}
				break
			}
			if location.Uncertain && location.KeptBecause == "" {
				location.KeptBecause = "The app catalogue is incomplete; this browser connection stays kept."
			}
			if err := record.revalidate(ctx); err != nil {
				issue(path, "This browser connection changed during the check and stays kept.")
				continue
			}
			charge := record.manifest.RetainedBytes() + record.program.RetainedBytes()
			if retainedProofBytes+charge > 8<<20 {
				issue(display, "Browser registration discovery reached its retained-evidence budget.")
				return parent.Err()
			}
			retainedProofBytes += charge
			seen[path] = true
			*retained += cost
			out.Locations = append(out.Locations, location)
			out.nativeHosts = append(out.nativeHosts, record)
		}
		if err := proof.Revalidate(ctx); err != nil {
			issue(display, "This browser’s registration folder changed during the check.")
		}
	}
	if parent.Err() != nil {
		return parent.Err()
	}
	if ctx.Err() != nil {
		issue(out.home, "Browser registration discovery reached its time budget.")
	}
	return nil
}

func relatedProgramPath(bundle Bundle, program string) (string, bool) {
	for _, root := range []string{bundle.Path, bundle.stamp.resolved} {
		if relative, ok := strings.CutPrefix(program, root+string(filepath.Separator)); ok && filepath.IsLocal(relative) {
			return relative, true
		}
	}
	return "", false
}
