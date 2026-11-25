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
	Name       string `json:"name"`
	BundleID   string `json:"bundleId"`
	Path       string `json:"path"`
	Kind       string `json:"kind"`
	ParentPath string `json:"parentPath,omitempty"`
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

const (
	embeddedComponentLimit = 128
	embeddedDirectoryLimit = 512
	embeddedEntryBudget    = 4096
	embeddedDepthLimit     = 4
	embeddedIssueLimit     = 160
)

type embeddedComponentCheck struct {
	report   *EmbeddedComponents
	device   uint64
	bytes    int64
	entries  int
	attempts int
	stopped  bool
}

func observeEmbeddedComponents(parent context.Context, bundle Bundle) *EmbeddedComponents {
	if bundle.stamp.infoPath != filepath.Join("Contents", "Info.plist") {
		return nil
	}
	ctx, cancel := context.WithTimeout(parent, 2*time.Second)
	defer cancel()
	check := embeddedComponentCheck{
		report: &EmbeddedComponents{Items: []EmbeddedComponent{}, Complete: true},
		device: bundle.stamp.directory.device,
		bytes:  2 << 20, entries: embeddedEntryBudget,
	}
	check.observe(ctx, bundle.Path, bundle.stamp.resolved, 1)
	if err := bundle.Revalidate(ctx); err != nil {
		check.report.Items = []EmbeddedComponent{}
		check.issue(bundle.Path, "The application could not be verified at the end of the component check.")
	}
	return check.report
}

func (check *embeddedComponentCheck) issue(path, message string) {
	check.report.Complete = false
	if len(check.report.Issues) < embeddedIssueLimit {
		check.report.Issues = append(check.report.Issues, CatalogueIssue{Path: path, Message: message})
	}
}

func (check *embeddedComponentCheck) observe(ctx context.Context, displayBundle, physicalBundle string, depth int) {
	for _, scope := range embeddedRoots {
		if check.stopped {
			return
		}
		display := filepath.Join(displayBundle, scope.path)
		if !relatedPlainPath(display) {
			check.issue(displayBundle, "A component folder has a location that could not be reported.")
			continue
		}
		physical := filepath.Join(physicalBundle, scope.path)
		if scope.kind == "login-item" {
			// Distinguish an absent Library from a linked or unavailable
			// Library whose LoginItems leaf happens to report ENOENT.
			library, libraryProof, err := openRelatedObject(ctx, filepath.Dir(physical), true)
			if errors.Is(err, os.ErrNotExist) {
				continue
			}
			if err != nil {
				check.issue(filepath.Dir(display), "The app’s Library folder could not be checked.")
				continue
			}
			library.Close()
			if libraryProof.Device() != check.device {
				check.issue(filepath.Dir(display), "The app’s Library folder is on a different volume.")
				continue
			}
		}
		dir, proof, err := openRelatedObject(ctx, physical, true)
		if errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil {
			check.issue(display, "This component folder could not be checked.")
			continue
		}
		if proof.Device() != check.device {
			dir.Close()
			check.issue(display, "This component folder is on a different volume.")
			continue
		}
		limit := min(embeddedDirectoryLimit, check.entries)
		names, readErr := dir.Readdirnames(limit + 1)
		dir.Close()
		if readErr != nil && !errors.Is(readErr, io.EOF) {
			check.issue(display, "Only part of this component folder could be read.")
		}
		if len(names) > limit {
			check.issue(display, "The component check reached its directory entry limit.")
			names = names[:limit]
		}
		check.entries -= len(names)
		slices.Sort(names)
		start := len(check.report.Items)
		for _, name := range names {
			if check.stopped {
				break
			}
			if !slices.Contains(scope.exts, strings.ToLower(filepath.Ext(name))) {
				continue
			}
			if depth > embeddedDepthLimit {
				check.issue(display, "This branch reaches the component depth limit.")
				break
			}
			if ctx.Err() != nil || check.attempts >= embeddedComponentLimit {
				check.issue(display, "The component check reached its limit.")
				check.stopped = true
				break
			}
			check.attempts++
			path := filepath.Join(display, name)
			if !relatedPlainPath(path) {
				check.issue(display, "A component has a location that could not be reported.")
				continue
			}
			item := EmbeddedComponent{Path: path, Kind: scope.kind}
			if depth > 1 {
				item.ParentPath = displayBundle
			}
			check.observeComponent(ctx, item, filepath.Join(physical, name), name, depth)
		}
		if err := proof.Revalidate(ctx); err != nil {
			check.report.Items = check.report.Items[:start]
			check.issue(display, "This component folder changed during the check.")
		}
	}
}

func (check *embeddedComponentCheck) observeComponent(ctx context.Context, item EmbeddedComponent, physical, name string, depth int) {
	data, proof, err := readRelatedMetadataOnDevice(ctx, filepath.Join(physical, "Contents", "Info.plist"), &check.bytes, &check.device)
	if err != nil {
		check.issue(item.Path, "This component’s local metadata could not be checked.")
		check.stopped = errors.Is(err, errRelatedBudget)
		return
	}
	fields, err := plist.StringsData(ctx, data, "CFBundleIdentifier", "CFBundleDisplayName", "CFBundleName")
	item.BundleID = fields["CFBundleIdentifier"]
	if err != nil || !validBundleIdentifier(item.BundleID) {
		check.issue(item.Path, "This component has no readable bundle identifier.")
		return
	}
	item.Name = cmp.Or(fields["CFBundleDisplayName"], fields["CFBundleName"], name)
	if !utf8.ValidString(item.Name) || len(item.Name) > 1024 || strings.ContainsFunc(item.Name, unicode.IsControl) {
		item.Name = name
	}
	start := len(check.report.Items)
	check.report.Items = append(check.report.Items, item)
	check.observe(ctx, item.Path, physical, depth+1)
	if err := proof.Revalidate(ctx); err != nil {
		check.report.Items = check.report.Items[:start]
		check.issue(item.Path, "The component changed while its contents were checked.")
	}
}
