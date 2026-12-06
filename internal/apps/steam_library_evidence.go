package apps

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"

	"github.com/doguyilmaz/ebb/internal/storage"
	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

type steamLibrary struct {
	path, displayPath string
	device            uint64
	mount, mountID    string
}

type steamManifest struct {
	path, gamePath string
	proof, game    walk.InspectionLocation
	library        steamLibrary
}

func steamLibraryEvidence(ctx context.Context, related RelatedCandidates, appID string) SteamShortcut {
	defaultPath := filepath.Join("Library", "Application Support", "Steam")
	primary := steamLibrary{path: filepath.Join(related.resolvedHome, defaultPath),
		displayPath: filepath.Join(related.home, defaultPath), device: related.homeStamp.device}
	remaining := int64(8 * relatedMetadataMaxBytes)
	primaryMatch, primaryError := primary.manifest(ctx, appID, &remaining)
	result := SteamShortcut{AppID: appID}
	indexPath := filepath.Join(primary.path, "steamapps", "libraryfolders.vdf")
	data, indexProof, err := readRelatedMetadataOnDevice(ctx, indexPath, &remaining, &primary.device)
	if errors.Is(err, os.ErrNotExist) {
		return result.withManifest(ctx, primaryMatch)
	}
	indexed, valid := steamIndexedLibraries(data, appID)
	if err != nil || !valid {
		result.LibraryCheck = "partial"
		return result.withManifest(ctx, primaryMatch)
	}

	partial := primaryError != nil && !errors.Is(primaryError, os.ErrNotExist)
	seen := map[string]bool{primary.path: true}
	var candidates []steamManifest
	if primaryError == nil {
		candidates = append(candidates, primaryMatch)
	}
	for _, entry := range indexed {
		if ctx.Err() != nil || remaining == 0 {
			partial = true
			break
		}
		library, valid := relatedSteamLibrary(ctx, related, entry.path)
		if !valid {
			partial = true
			continue
		}
		if seen[library.path] {
			continue
		}
		seen[library.path] = true
		match, err := library.manifest(ctx, appID, &remaining)
		if err == nil {
			candidates = append(candidates, match)
		} else if entry.listed || !errors.Is(err, os.ErrNotExist) || !library.steamappsAvailable(ctx) {
			partial = true
		}
	}
	if indexProof.Revalidate(ctx) != nil {
		result.LibraryCheck = "partial"
		return result.withManifest(ctx, primaryMatch)
	}

	var matched steamManifest
	for _, candidate := range candidates {
		if !candidate.current(ctx) {
			partial = true
			continue
		}
		if matched.path == "" {
			matched = candidate
		} else if !matched.proof.SameObject(candidate.proof) {
			result.LibraryCheck = "multiple"
			return result
		}
	}
	result.LibraryCheck = "checked"
	if partial {
		result.LibraryCheck = "partial"
	}
	return result.withManifest(ctx, matched)
}

func relatedSteamLibrary(ctx context.Context, related RelatedCandidates, path string) (steamLibrary, bool) {
	if !relatedPlainPath(path) {
		return steamLibrary{}, false
	}
	for _, home := range []string{related.home, related.resolvedHome} {
		if relative, ok := strings.CutPrefix(path, home+"/"); ok {
			displayed := filepath.Join(related.home, relative)
			for _, cloud := range storage.CloudProtectionRoots(related.home) {
				if displayed == cloud || strings.HasPrefix(displayed, cloud+"/") {
					return steamLibrary{}, false
				}
			}
			return steamLibrary{path: filepath.Join(related.resolvedHome, relative), displayPath: displayed,
				device: related.homeStamp.device}, true
		}
	}
	if !strings.HasPrefix(path, "/Volumes/") {
		return steamLibrary{}, false
	}
	var mount volume.Disk
	for _, disk := range volume.Disks() {
		if len(disk.Path) > len(mount.Path) && (path == disk.Path || strings.HasPrefix(path, disk.Path+"/")) {
			mount = disk
		}
	}
	if mount.Network || !strings.HasPrefix(mount.Path, "/Volumes/") {
		return steamLibrary{}, false
	}
	observed, err := walk.ObserveMountedScanRoot(ctx, mount.Path, mount.MountID)
	if err != nil {
		return steamLibrary{}, false
	}
	root, err := walk.ReadInspectionParent(ctx, mount.Path)
	if err != nil || root.ResolvedPath() != mount.Path || walk.VerifyScanRootIdentity(ctx, mount.Path, observed.Identity) != nil {
		return steamLibrary{}, false
	}
	return steamLibrary{path: path, displayPath: path, device: root.Device(), mount: mount.Path, mountID: observed.Identity}, true
}

func (l steamLibrary) steamappsAvailable(ctx context.Context) bool {
	folder, proof, err := openRelatedObject(ctx, filepath.Join(l.path, "steamapps"), true)
	if err != nil {
		return false
	}
	folder.Close()
	return proof.Device() == l.device && (l.mount == "" || walk.VerifyScanRootIdentity(ctx, l.mount, l.mountID) == nil)
}

func (l steamLibrary) manifest(ctx context.Context, appID string, remaining *int64) (steamManifest, error) {
	name := "appmanifest_" + appID + ".acf"
	steamapps := filepath.Join(l.path, "steamapps")
	data, proof, err := readRelatedMetadataOnDevice(ctx, filepath.Join(steamapps, name), remaining, &l.device)
	if err != nil {
		return steamManifest{}, err
	}
	directory := steamManifestDirectory(data, appID)
	if directory == "" {
		return steamManifest{}, os.ErrInvalid
	}
	match := steamManifest{path: filepath.Join(l.displayPath, "steamapps", name), proof: proof, library: l}
	game, location, err := openRelatedObject(ctx, filepath.Join(steamapps, "common", directory), true)
	if err == nil {
		game.Close()
		if location.Device() == l.device {
			match.game = location
			match.gamePath = filepath.Join(l.displayPath, "steamapps", "common", directory)
		}
	}
	return match, nil
}

func (m steamManifest) current(ctx context.Context) bool {
	return m.path != "" && m.proof.Revalidate(ctx) == nil && (m.library.mount == "" ||
		walk.VerifyScanRootIdentity(ctx, m.library.mount, m.library.mountID) == nil)
}

func (result SteamShortcut) withManifest(ctx context.Context, match steamManifest) SteamShortcut {
	if match.current(ctx) {
		result.ManifestPath = match.path
		if match.gamePath != "" && match.game.Revalidate(ctx) == nil {
			result.GamePath = match.gamePath
		}
	}
	return result
}
