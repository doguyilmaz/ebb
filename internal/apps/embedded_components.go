package apps

import (
	"cmp"
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/plist"
)

// EmbeddedComponent is a declaration in the selected bundle. It never becomes
// a related-file claim, a registration result or a separate removal scope.
type EmbeddedComponent struct {
	Name     string `json:"name"`
	BundleID string `json:"bundleId"`
	Path     string `json:"path"`
	Kind     string `json:"kind"`
}

type EmbeddedComponents struct {
	Items    []EmbeddedComponent `json:"items"`
	Complete bool                `json:"complete"`
	Issues   []CatalogueIssue    `json:"issues,omitempty"`
}

var embeddedRoots = []struct {
	path string
	kind string
	exts []string
}{
	{"Contents/Library/LoginItems", "login-item", []string{".app"}},
	{"Contents/XPCServices", "xpc-service", []string{".xpc"}},
	{"Contents/PlugIns", "extension", []string{".appex", ".plugin", ".bundle"}},
	{"Contents/Helpers", "helper-app", []string{".app"}},
	{"Contents/MacOS", "helper-app", []string{".app"}},
}

const embeddedComponentLimit = 128
const embeddedDirectoryLimit = 512

func observeEmbeddedComponents(parent context.Context, bundle Bundle) *EmbeddedComponents {
	if bundle.stamp.infoPath != filepath.Join("Contents", "Info.plist") {
		return nil
	}
	ctx, cancel := context.WithTimeout(parent, 2*time.Second)
	defer cancel()
	report := &EmbeddedComponents{Items: []EmbeddedComponent{}, Complete: true}
	issue := func(path, message string) {
		report.Complete = false
		report.Issues = append(report.Issues, CatalogueIssue{Path: path, Message: message})
	}
	remaining := int64(2 << 20)
	attempts := 0
	for _, scope := range embeddedRoots {
		display := filepath.Join(bundle.Path, scope.path)
		if !relatedPlainPath(display) {
			issue(bundle.Path, "A component folder has a location that could not be reported.")
			continue
		}
		physical := filepath.Join(bundle.stamp.resolved, scope.path)
		if scope.kind == "login-item" {
			// Distinguish an absent Library from a linked or unavailable
			// Library whose LoginItems leaf happens to report ENOENT.
			library, _, err := openRelatedObject(ctx, filepath.Dir(physical), true)
			if errors.Is(err, os.ErrNotExist) {
				continue
			}
			if err != nil {
				issue(filepath.Dir(display), "The app’s Library folder could not be checked.")
				continue
			}
			library.Close()
		}
		dir, proof, err := openRelatedObject(ctx, physical, true)
		if errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil {
			issue(display, "This component folder could not be checked.")
			continue
		}
		names, readErr := dir.Readdirnames(embeddedDirectoryLimit + 1)
		dir.Close()
		if readErr != nil && !errors.Is(readErr, io.EOF) {
			issue(display, "Only part of this component folder could be read.")
		}
		if len(names) > embeddedDirectoryLimit {
			issue(display, "This component folder reached the entry limit.")
			names = names[:embeddedDirectoryLimit]
		}
		slices.Sort(names)
		start := len(report.Items)
		for _, name := range names {
			if !slices.Contains(scope.exts, strings.ToLower(filepath.Ext(name))) {
				continue
			}
			if ctx.Err() != nil || attempts >= embeddedComponentLimit {
				issue(display, "The component check reached its limit.")
				break
			}
			attempts++
			path := filepath.Join(display, name)
			if !relatedPlainPath(path) {
				issue(display, "A component has a location that could not be reported.")
				continue
			}
			data, _, err := readRelatedMetadata(ctx, filepath.Join(physical, name, "Contents", "Info.plist"), &remaining)
			if err != nil {
				issue(path, "This component’s local metadata could not be checked.")
				if errors.Is(err, errRelatedBudget) {
					break
				}
				continue
			}
			fields, err := plist.StringsData(ctx, data, "CFBundleIdentifier", "CFBundleDisplayName", "CFBundleName")
			id := fields["CFBundleIdentifier"]
			if err != nil || !validBundleIdentifier(id) {
				issue(path, "This component has no readable bundle identifier.")
				continue
			}
			title := cmp.Or(fields["CFBundleDisplayName"], fields["CFBundleName"], name)
			if !utf8.ValidString(title) || len(title) > 1024 || strings.ContainsFunc(title, unicode.IsControl) {
				title = name
			}
			report.Items = append(report.Items, EmbeddedComponent{Name: title, BundleID: id, Path: path, Kind: scope.kind})
		}
		if err := proof.Revalidate(ctx); err != nil {
			report.Items = report.Items[:start]
			issue(display, "This component folder changed during the check.")
		}
	}
	if err := bundle.Revalidate(ctx); err != nil {
		report.Items = []EmbeddedComponent{}
		issue(bundle.Path, "The application could not be verified at the end of the component check.")
	}
	return report
}
