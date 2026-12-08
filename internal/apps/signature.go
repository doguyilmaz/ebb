package apps

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"strings"
)

// AppSignature contains declared signing metadata, not a code-validity or
// notarization assessment. Group membership is a discovery hint, never deletion authority.
type AppSignature struct {
	MetadataChecked bool     `json:"metadataChecked,omitempty"`
	State           string   `json:"state"` // recorded | unsigned | unavailable
	AdHoc           bool     `json:"adHoc,omitempty"`
	Identifier      string   `json:"identifier,omitempty"`
	Team            string   `json:"team,omitempty"`
	Signer          string   `json:"signer,omitempty"`
	CodeHash        string   `json:"codeHash,omitempty"`
	Groups          []string `json:"groups"`
	Complete        bool     `json:"complete"`
}

func readAppSignature(ctx context.Context, bundle Bundle) (AppSignature, error) {
	if err := ctx.Err(); err != nil {
		return AppSignature{}, err
	}
	unavailable := AppSignature{State: "unavailable", Groups: []string{}}
	// The native reader must not open a FIFO or follow a main-executable alias
	// outside the selected bundle. This is supplemental metadata, not a launch.
	if bundle.Executable == "" {
		return unavailable, nil
	}
	root, err := os.OpenRoot(bundle.Path)
	if err != nil {
		return unavailable, nil
	}
	defer root.Close()
	var executable os.FileInfo
	var executablePath string
	for _, location := range []string{filepath.Join("Contents", "MacOS", bundle.Executable), filepath.Join("WrappedBundle", bundle.Executable)} {
		info, err := root.Lstat(location)
		if errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil || !info.Mode().IsRegular() || bundleDataless(info) || info.Size() > 512<<20 {
			return unavailable, nil
		}
		executable = info
		executablePath = location
		break
	}
	if executable == nil {
		return unavailable, nil
	}
	if err := bundle.Revalidate(ctx); err != nil {
		return AppSignature{}, err
	}
	result := nativeAppSignature(bundle.stamp.resolved)
	if err := ctx.Err(); err != nil {
		return AppSignature{}, err
	}
	if err := bundle.Revalidate(ctx); err != nil {
		return AppSignature{}, err
	}
	current, err := root.Lstat(executablePath)
	if err != nil {
		return AppSignature{}, errors.New("application executable changed while reading its signing details")
	}
	before, beforeError := identity(executable)
	after, afterError := identity(current)
	if beforeError != nil || afterError != nil || before != after {
		return AppSignature{}, errors.New("application executable changed while reading its signing details")
	}
	return normalizeAppSignature(result), nil
}

func normalizeAppSignature(value AppSignature) AppSignature {
	if value.State != "recorded" && value.State != "unsigned" {
		return AppSignature{State: "unavailable", Groups: []string{}}
	}
	if value.State == "unsigned" {
		return AppSignature{State: "unsigned", Groups: []string{}, Complete: true}
	}
	for _, text := range []string{value.Identifier, value.Team, value.Signer, value.CodeHash} {
		if len(text) > 4096 || strings.ContainsAny(text, "\x00\n\r") {
			return AppSignature{State: "unavailable", Groups: []string{}}
		}
	}
	groups := []string{}
	if len(value.Groups) > 64 {
		value.Complete = false
		value.Groups = value.Groups[:64]
	}
	for _, group := range value.Groups {
		if !validAppGroup(group) {
			value.Complete = false
			continue
		}
		if !slices.Contains(groups, group) {
			groups = append(groups, group)
		}
	}
	slices.Sort(groups)
	value.Groups = groups
	return value
}

func validAppGroup(value string) bool {
	if len(value) < 3 || len(value) > 255 || !strings.Contains(value, ".") {
		return false
	}
	for _, part := range strings.Split(value, ".") {
		if part == "" || strings.ContainsFunc(part, func(r rune) bool {
			return !(r >= 'a' && r <= 'z' || r >= 'A' && r <= 'Z' || r >= '0' && r <= '9' || r == '-' || r == '_')
		}) {
			return false
		}
	}
	return true
}

func cloneAppSignature(value AppSignature) AppSignature {
	value.Groups = slices.Clone(value.Groups)
	return value
}
