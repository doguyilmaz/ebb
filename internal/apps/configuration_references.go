package apps

import (
	"bytes"
	"context"
	"errors"
	"io/fs"
	"path/filepath"
	"slices"
	"strings"
	"unicode/utf8"
)

var referenceSettingsPaths = [...]string{
	".zshrc", ".zprofile", ".zshenv", ".bashrc", ".bash_profile", ".profile",
	".config/fish/config.fish", ".codex/config.toml", ".codex/hooks.json",
	".claude/settings.json", ".claude.json", ".cursor/mcp.json", ".cursor/hooks.json",
	".gemini/settings.json",
}

type ConfigurationReference struct {
	Path string `json:"path"`
	Line int    `json:"line"`
}

type ConfigurationReferences struct {
	Locations    []ConfigurationReference `json:"locations"`
	FilesChecked int                      `json:"filesChecked"`
	FilesSkipped int                      `json:"filesSkipped"`
	Limited      bool                     `json:"limited"`
}

// FindConfigurationReferences searches only the listed settings below the
// account's canonical home. Results contain locations, never settings text.
func FindConfigurationReferences(ctx context.Context, home string, removedPaths []string) (ConfigurationReferences, error) {
	const maxLocations = 100
	result := ConfigurationReferences{Locations: []ConfigurationReference{}}
	resolved, err := filepath.EvalSymlinks(home)
	if err != nil {
		return result, err
	}
	if resolved == "/" || !relatedPlainPath(resolved) {
		return result, fs.ErrInvalid
	}
	folder, proof, err := openRelatedObject(ctx, resolved, true)
	if err != nil {
		return result, err
	}
	folder.Close()
	needles := configurationReferencePaths(home, resolved, removedPaths)
	remaining := int64(len(referenceSettingsPaths) * relatedMetadataMaxBytes)
	device := proof.Device()
	for _, relative := range referenceSettingsPaths {
		if err := ctx.Err(); err != nil {
			return ConfigurationReferences{}, err
		}
		path := filepath.Join(resolved, relative)
		text, _, err := readRelatedMetadataOnDevice(ctx, path, &remaining, &device)
		switch {
		case errors.Is(err, fs.ErrNotExist):
			continue
		case err != nil || bytes.ContainsRune(text, 0) || !utf8.Valid(text):
			result.FilesSkipped++
			continue
		}
		result.FilesChecked++
		text = bytes.ReplaceAll(text, []byte(`\/`), []byte("/"))
		number := 0
		for line := range bytes.SplitSeq(text, []byte("\n")) {
			number++
			if number%128 == 0 && ctx.Err() != nil {
				return ConfigurationReferences{}, ctx.Err()
			}
			if !slices.ContainsFunc(needles, func(path string) bool { return hasPathReference(line, path) }) {
				continue
			}
			if len(result.Locations) == maxLocations {
				result.Limited = true
				break
			}
			result.Locations = append(result.Locations, ConfigurationReference{Path: path, Line: number})
		}
		if result.Limited {
			break
		}
	}
	// Retire all results if the home moved or the directory was replaced.
	if path, err := filepath.EvalSymlinks(home); err != nil || path != resolved {
		return ConfigurationReferences{}, errors.New("the home location changed during the check")
	}
	if err := proof.Revalidate(ctx); err != nil {
		return ConfigurationReferences{}, err
	}
	return result, ctx.Err()
}

func configurationReferencePaths(home, resolved string, paths []string) []string {
	var needles []string
	for _, path := range paths {
		if !relatedPlainPath(path) || path == "/" {
			continue
		}
		if !slices.Contains(needles, path) {
			needles = append(needles, path)
		}
		for _, base := range []string{home, resolved} {
			relative, err := filepath.Rel(base, path)
			if err != nil || relative == "." || !filepath.IsLocal(relative) {
				continue
			}
			for _, prefix := range []string{"~/", "$HOME/", "${HOME}/"} {
				if shorthand := prefix + relative; !slices.Contains(needles, shorthand) {
					needles = append(needles, shorthand)
				}
			}
		}
	}
	return needles
}

func hasPathReference(line []byte, path string) bool {
	offset := 0
	for offset < len(line) {
		index := bytes.Index(line[offset:], []byte(path))
		if index < 0 {
			return false
		}
		start := offset + index
		end := start + len(path)
		if (start == 0 || strings.ContainsRune(" \t\r=:'\"([{,;", rune(line[start-1]))) &&
			(end == len(line) || strings.ContainsRune("/ \t\r'\"\x60)]},;", rune(line[end]))) {
			return true
		}
		offset = start + 1
	}
	return false
}
