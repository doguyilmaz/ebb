package apps

import (
	"context"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"text/scanner"
)

// SteamShortcut is evidence from a launcher and, when available, the exact
// matching manifest in the default library. It is never a removal target.
type SteamShortcut struct {
	AppID        string `json:"appId"`
	ManifestPath string `json:"manifestPath,omitempty"`
	GamePath     string `json:"gamePath,omitempty"`
}

const steamLauncherLimit = 4096

var steamLaunchCommand = regexp.MustCompile(`^(?:exec[ \t]+)?(?:/usr/bin/)?open[ \t]+(?:"steam://(?:run|rungameid|launch)/([0-9]+)"|'steam://(?:run|rungameid|launch)/([0-9]+)'|steam://(?:run|rungameid|launch)/([0-9]+))$`)

func steamLauncherID(data []byte) string {
	if len(data) > steamLauncherLimit {
		return ""
	}
	shebang, script, _ := strings.Cut(string(data), "\n")
	if !strings.HasPrefix(shebang, "#!") {
		return ""
	}
	switch strings.Join(strings.Fields(shebang[2:]), " ") {
	case "/bin/sh", "/bin/bash", "/bin/zsh", "/usr/bin/env sh", "/usr/bin/env bash", "/usr/bin/env zsh":
	default:
		return ""
	}
	var appID string
	for line := range strings.SplitSeq(script, "\n") {
		line = strings.Trim(line, " \t\r")
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		match := steamLaunchCommand.FindStringSubmatch(line)
		if appID != "" || match == nil {
			return ""
		}
		appID = match[1] + match[2] + match[3]
	}
	value, err := strconv.ParseUint(appID, 10, 32)
	if err != nil || value == 0 || strconv.FormatUint(value, 10) != appID {
		return ""
	}
	return appID
}

// Read only the two direct fields that bind the default library directory.
// AppState may contain nested depot and update records with unrelated fields.
func steamManifestDirectory(data []byte, appID string) string {
	var tokens scanner.Scanner
	tokens.Init(strings.NewReader(string(data)))
	tokens.Mode = scanner.ScanStrings | scanner.ScanComments | scanner.SkipComments
	tokens.Error = func(*scanner.Scanner, string) {}
	if tokens.Scan() != scanner.String || !strings.EqualFold(tokens.TokenText(), `"AppState"`) || tokens.Scan() != '{' {
		return ""
	}
	var declaredID, directory string
	var foundID, foundDirectory bool
	depth := 1
	for depth > 0 {
		key := tokens.Scan()
		if key == '}' {
			depth--
			continue
		}
		if key != scanner.String {
			return ""
		}
		name := tokens.TokenText()
		isID := depth == 1 && strings.EqualFold(name, `"appid"`)
		isDirectory := depth == 1 && strings.EqualFold(name, `"installdir"`)
		value := tokens.Scan()
		if value == '{' && !isID && !isDirectory && depth < 16 {
			depth++
			continue
		}
		if value != scanner.String {
			return ""
		}
		if isID {
			if foundID {
				return ""
			}
			foundID = true
			declaredID, _ = strconv.Unquote(tokens.TokenText())
		}
		if isDirectory {
			if foundDirectory {
				return ""
			}
			foundDirectory = true
			directory, _ = strconv.Unquote(tokens.TokenText())
		}
	}
	if tokens.Scan() != scanner.EOF || tokens.ErrorCount != 0 || declaredID != appID || directory == "" ||
		directory == "." || directory == ".." || strings.ContainsAny(directory, `/\:`) || len(directory) > 255 ||
		!relatedPlainPath("/"+directory) {
		return ""
	}
	return directory
}

func observeSteamShortcut(ctx context.Context, bundle Bundle, related RelatedCandidates) *SteamShortcut {
	if bundle.Executable == "" || bundle.SystemProtected || bundle.Apple {
		return nil
	}
	executable := filepath.Join(bundle.stamp.resolved, "Contents", "MacOS", bundle.Executable)
	info, err := os.Lstat(executable)
	if err != nil || !info.Mode().IsRegular() || info.Mode().Perm()&0111 == 0 || info.Size() > steamLauncherLimit {
		return nil
	}
	stamp, err := identity(info)
	if err != nil {
		return nil
	}
	remaining := int64(steamLauncherLimit)
	data, proof, err := readRelatedMetadataOnDevice(ctx, executable, &remaining, &bundle.stamp.directory.device)
	if err != nil || !proof.MatchesObject(stamp.device, stamp.inode) {
		return nil
	}
	appID := steamLauncherID(data)
	if appID == "" {
		return nil
	}
	info, err = os.Lstat(executable)
	if err != nil {
		return nil
	}
	current, err := identity(info)
	if err != nil || current != stamp || proof.Revalidate(ctx) != nil {
		return nil
	}
	result := &SteamShortcut{AppID: appID}
	steamapps := filepath.Join(related.resolvedHome, "Library", "Application Support", "Steam", "steamapps")
	manifest := filepath.Join(steamapps, "appmanifest_"+appID+".acf")
	remaining = relatedMetadataMaxBytes
	data, _, err = readRelatedMetadataOnDevice(ctx, manifest, &remaining, &related.homeStamp.device)
	if err != nil {
		return result
	}
	directory := steamManifestDirectory(data, appID)
	if directory == "" {
		return result
	}
	result.ManifestPath = filepath.Join(related.home, "Library", "Application Support", "Steam", "steamapps", filepath.Base(manifest))
	gamePath := filepath.Join(steamapps, "common", directory)
	game, location, err := openRelatedObject(ctx, gamePath, true)
	if err == nil {
		game.Close()
		if location.Device() == related.homeStamp.device {
			result.GamePath = filepath.Join(filepath.Dir(result.ManifestPath), "common", directory)
		}
	}
	return result
}
