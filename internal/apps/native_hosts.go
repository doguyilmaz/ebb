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
	Browser string `json:"browser"`
	Program string `json:"program"`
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

// These are documented per-user registry roots, not guessed browser profiles.
// System-wide, custom-profile and other browser registries remain separate work.
var nativeHostRegistries = []struct{ browser, relative string }{
	{"Google Chrome", "Library/Application Support/Google/Chrome/NativeMessagingHosts"},
	{"Chrome for Testing", "Library/Application Support/Google/ChromeForTesting/NativeMessagingHosts"},
	{"Chromium", "Library/Application Support/Chromium/NativeMessagingHosts"},
	{"Firefox", "Library/Application Support/Mozilla/NativeMessagingHosts"},
}

func discoverNativeHosts(parent context.Context, out *RelatedCandidates, catalogue Catalogue, seen map[string]bool, retained *int, issue func(string, string)) error {
	ctx, cancel := context.WithTimeout(parent, 2*time.Second)
	defer cancel()
	remainingBytes := int64(4 << 20)
	var retainedProofBytes uint64
	for _, registry := range nativeHostRegistries {
		display := filepath.Join(out.home, registry.relative)
		if err := ctx.Err(); err != nil {
			if parent.Err() != nil {
				return parent.Err()
			}
			issue(display, "Browser registration discovery reached its time budget.")
			break
		}
		physical := filepath.Join(out.resolvedHome, registry.relative)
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
			reference := &NativeHostReference{Browser: registry.browser, Program: program}
			location := RelatedLocation{Path: path, Relation: "native-host", NativeHost: reference, Uncertain: !catalogue.Complete}
			record := nativeHostProof{manifest: manifest, digest: sha256.Sum256(data)}
			target, targetProof, targetErr := openRelatedObject(ctx, filepath.Join(out.bundle.stamp.resolved, relative), false)
			if targetErr == nil {
				target.Close()
				record.program, record.hasProgram = targetProof, true
			} else {
				location.Uncertain = true
				location.KeptBecause = "The registration points inside this app, but its program could not be verified. This connection stays kept."
			}
			for _, sibling := range catalogue.Bundles {
				if sameBundleDirectory(sibling, out.bundle) {
					continue
				}
				kind := ""
				switch {
				case strings.EqualFold(sibling.BundleID, out.bundle.BundleID):
					kind = "same-identifier"
				case relatedWithin(filepath.Join(out.bundle.stamp.resolved, relative), sibling.stamp.resolved):
					kind = "program-location"
				}
				if kind == "" {
					continue
				}
				out.recordSharedMatch(&location, applicationMatch(sibling, kind))
				location.KeptBecause = "Another installed app may use this browser connection. It stays kept."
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
