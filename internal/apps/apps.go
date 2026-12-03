// Package apps finds the apps on the scanned disk, what each keeps in the
// Library besides its bundle, and what apps that are gone left behind.
package apps

import (
	"cmp"
	"context"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/plist"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

type App struct {
	Name                   string           `json:"name"`
	BundleID               string           `json:"bundleId"`
	Version                string           `json:"version,omitempty"`
	Path                   string           `json:"path"`
	Bytes                  uint64           `json:"bytes"`
	Alloc                  uint64           `json:"alloc"`
	Apple                  bool             `json:"apple"`     // publisher identifier; old saved records retain conservative removal policy
	RootOwned              bool             `json:"rootOwned"` // installed by root; deletion depends on parent permissions, ACLs and flags
	RequiresAuthorization  bool             `json:"requiresAuthorization"`
	Executable             string           `json:"executable"`
	Protection             string           `json:"protection,omitempty"` // read projection for the saved app bundle
	Leftovers              []finding.Target `json:"leftovers"`
	LeftoverBytes          uint64           `json:"leftoverBytes"`
	SharedPaths            []string         `json:"sharedPaths,omitempty"` // shared or group-container data; never removed automatically
	liveRemovalAllowed     bool
	absence                *AbsentApplication
	installedLaunchAgents  map[string]launchAgentProof
	inspectedBundle        Bundle
	historicalLaunchAgents map[string]historicalLaunchAgent
}

func (a App) AbsentApplication() *AbsentApplication {
	if a.absence == nil {
		return nil
	}
	copy := *a.absence
	return &copy
}

// HistoricalLaunchAgentCheck is available only for an exact file selected
// from a private inspection. JSON cannot supply a check.
func (a App) HistoricalLaunchAgentCheck(path string) func(context.Context) error {
	if proof, ok := a.historicalLaunchAgents[path]; ok {
		return proof.checkBeforeTrash
	}
	return nil
}

// InstalledLaunchAgentCheck grants service control only for an exact file
// selected from a private installed-app inspection.
func (a App) InstalledLaunchAgentCheck(path string, env sys.Env) func(context.Context) (bool, error) {
	proof, ok := a.installedLaunchAgents[path]
	if !ok {
		return nil
	}
	bundle, shared := a.inspectedBundle, env.SharedLaunchAgentDirectory()
	return func(ctx context.Context) (bool, error) {
		return proof.prepareTrash(ctx, env, bundle, shared)
	}
}

func (a App) Total() uint64 { return a.Bytes + a.LeftoverBytes }

type Source struct {
	Env   sys.Env
	Tree  *tree.Tree
	Links volume.Firmlinks
}

// place is a Library folder where apps keep things, and how an entry there
// is named after the app.
type place struct {
	dir   string
	match func(entry, id string, names []string) bool
}

var places = []place{
	{"Containers", byID},
	{"Group Containers", byGroup},
	{"Application Support", byIDOrName},
	{"Caches", byIDOrName},
	{"Logs", byIDOrName},
	{"Saved Application State", withSuffix(".savedstate")},
	{"HTTPStorages", func(e, id string, _ []string) bool {
		return byID(e, id, nil) || withSuffix(".binarycookies")(e, id, nil)
	}},
	{"WebKit", byID},
	{"Application Scripts", byID},
	{"Preferences", withSuffix(".plist")},
	{byHostPreferences, byHostPreference},
	{"Cookies", withSuffix(".binarycookies")},
	{"LaunchAgents", withSuffix(".plist")},
}

// byID: the bundle ID itself, or one of its own sub-identifiers (helpers,
// extensions). Two-label IDs only match exactly, so a vendor's other apps stay out.
func byID(e, id string, _ []string) bool {
	suffix, ok := strings.CutPrefix(e, id)
	return ok && (suffix == "" || suffix[0] == '.' && strings.Count(id, ".") >= 2)
}

func byIDOrName(e, id string, names []string) bool {
	return byID(e, id, nil) || slices.Contains(names, e)
}

// byGroup: group.<id>, or <team id>.<id> as App Store apps name shared containers.
func byGroup(e, id string, _ []string) bool {
	if rest, ok := strings.CutPrefix(e, "group."); ok {
		return byID(rest, id, nil)
	}
	return len(e) > 11 && e[10] == '.' && alnum(e[:10]) && byID(e[11:], id, nil)
}

func alnum(s string) bool {
	return !strings.ContainsFunc(s, func(r rune) bool { return !(r >= 'a' && r <= 'z' || r >= '0' && r <= '9') })
}

func withSuffix(sfx string) func(string, string, []string) bool {
	return func(e, id string, _ []string) bool {
		base, ok := strings.CutSuffix(e, sfx)
		return ok && byID(base, id, nil)
	}
}

func (s Source) library(dir string) string { return filepath.Join(s.Env.Home(), "Library", dir) }

// entries lists each place once, for every app to match against.
func (s Source) entries(ctx context.Context, installed []info) savedLibraryEntries {
	out := map[string][]libraryEntry{}
	for _, p := range places {
		dir := s.library(p.dir)
		id, ok := s.Tree.Lookup(s.Links.Real(dir))
		if !ok || s.Tree.Node(id).Flags&(tree.FlagDenied|tree.FlagMount) != 0 {
			continue
		}
		if s.Tree.Node(id).Flags&tree.FlagPartial != 0 {
			for _, child := range s.Tree.Children(id) {
				if p.dir == byHostPreferences && s.Tree.Node(child).Kind != tree.KindFile {
					continue
				}
				name := s.Tree.Node(child).Name
				out[p.dir] = append(out[p.dir], libraryEntry{name: name, folded: strings.ToLower(name)})
			}
			continue
		}
		if p.dir == byHostPreferences {
			// Enumerate through the bounded home root, never an escaped parent
			// alias. The ordinary saved inventory has no uncertain-candidate UI.
			before, err := os.Lstat(dir)
			if err != nil || !before.IsDir() {
				continue
			}
			home, err := filepath.EvalSymlinks(s.Env.Home())
			if err != nil {
				continue
			}
			remaining := 32768
			err = walk.VisitDirectory(ctx, home, filepath.Join("Library", p.dir), func(entry walk.DirectoryEntry) error {
				remaining--
				if remaining < 0 {
					return errRelatedBudget
				}
				if entry.Err == nil && entry.Kind == tree.KindFile {
					out[p.dir] = append(out[p.dir], libraryEntry{name: entry.Name, folded: strings.ToLower(entry.Name)})
				}
				return nil
			})
			after, afterErr := os.Lstat(dir)
			if err != nil || afterErr != nil || !os.SameFile(before, after) {
				delete(out, p.dir)
			}
			continue
		}
		des, _ := os.ReadDir(dir)
		for _, de := range des {
			name := de.Name()
			out[p.dir] = append(out[p.dir], libraryEntry{name: name, folded: strings.ToLower(name)})
		}
	}
	return indexSavedEntries(out, installed)
}

// target sizes a path from the tree; a small file the tree only counted in
// its folder is measured on disk.
func (s Source) target(path string) (finding.Target, bool) {
	t := finding.Target{Path: s.Links.Display(path)}
	if id, ok := s.Tree.Lookup(s.Links.Real(path)); ok {
		if s.Tree.Node(id).Flags&tree.FlagPartial != 0 {
			return t, false
		}
		t.Bytes, t.Alloc = s.Tree.Reclaimable(id), s.Tree.Node(id).Alloc
		return t, true
	}
	// Only a scanned, readable directory can vouch for a folded small file.
	// In particular, scanning Applications alone must not pull unrelated
	// Library files into the removal UI. Larger or newly created files need
	// their own scan node, matching the planner's small-file fallback.
	parent, ok := s.Tree.Lookup(filepath.Dir(s.Links.Real(path)))
	if !ok {
		return t, false
	}
	n := s.Tree.Node(parent)
	if n.Kind != tree.KindDir || n.Flags&(tree.FlagDenied|tree.FlagMount|tree.FlagPartial) != 0 {
		return t, false
	}
	fi, err := os.Lstat(path)
	if err != nil || !fi.Mode().IsRegular() {
		return t, false
	}
	if st, ok := fi.Sys().(*syscall.Stat_t); ok {
		if st.Blocks*512 >= 1<<20 {
			return t, false
		}
		t.Bytes = uint64(st.Blocks) * 512
		t.Alloc = t.Bytes
		return t, true
	}
	return t, false
}

// Installed lists apps in standard app locations and the chosen scan folder
// (and one folder deep, for vendor folders) as the scan saw them, biggest
// first. complete is false when an app could not be identified: then what
// other apps left behind cannot be told apart from what it uses.
func (s Source) Installed(ctx context.Context) (out []App, complete bool) {
	bundles := s.scannedBundles()
	infos := make([]info, len(bundles))
	errs := make([]error, len(bundles))
	sem := make(chan struct{}, 4)
	var wg sync.WaitGroup
	for i, b := range bundles {
		wg.Go(func() {
			sem <- struct{}{}
			defer func() { <-sem }()
			infos[i], errs[i] = readInfo(ctx, s.Env, b)
		})
	}
	wg.Wait()
	complete = len(bundles) > 0 && s.Tree.Node(s.Tree.Root()).Flags&tree.FlagInspection == 0
	entries := s.entries(ctx, infos)
	for i, b := range bundles {
		in := infos[i]
		if errs[i] != nil || in.id == "" {
			complete = false
			continue
		}
		a := App{Name: in.name, BundleID: in.id, Version: in.version, Executable: in.exec, Path: s.Links.Display(b),
			Apple: strings.HasPrefix(strings.ToLower(in.id), "com.apple."), RootOwned: rootOwned(b)}
		a.RequiresAuthorization = a.RootOwned && !CanTrashBundle(b)
		if t, ok := s.target(b); ok {
			a.Bytes, a.Alloc = t.Bytes, t.Alloc
		}
		a.Leftovers = s.leftovers(entries, in.id, []string{in.name, strings.TrimSuffix(filepath.Base(b), ".app")})
		s.addKnownLocations(&a)
		slices.SortFunc(a.Leftovers, func(x, y finding.Target) int { return cmp.Compare(y.Bytes, x.Bytes) })
		for _, t := range a.Leftovers {
			a.LeftoverBytes += t.Bytes
		}
		out = append(out, a)
	}
	// An exact name/identifier match is evidence of a relationship, not exclusive
	// ownership. Preserve data claimed by multiple installed bundles, including
	// duplicate installations. Group containers may also be used by extensions
	// or apps outside the scanned roots, so they always require separate review.
	markSharedLocations(out)
	slices.SortFunc(out, func(x, y App) int { return cmp.Or(cmp.Compare(y.Total(), x.Total()), cmp.Compare(x.Name, y.Name)) })
	return out, complete
}

func (s Source) leftovers(entries savedLibraryEntries, id string, names []string) []finding.Target {
	id = strings.ToLower(id)
	var ln []string
	for _, n := range names {
		// Very short names would match folders that are not the app's.
		if n = strings.ToLower(n); len(n) >= 3 && !slices.Contains(ln, n) {
			ln = append(ln, n)
		}
	}
	var out []finding.Target
	for _, p := range places {
		for _, e := range entries.candidates(p.dir, id) {
			if !p.match(e.folded, id, ln) {
				continue
			}
			path := filepath.Join(s.library(p.dir), e.name)
			if p.dir == byHostPreferences {
				_, standard, _ := byHostDomain(e.folded)
				if !standard {
					continue
				}
				info, err := os.Lstat(path)
				if err != nil || !info.Mode().IsRegular() {
					continue
				}
				if node, found := s.Tree.Lookup(s.Links.Real(path)); found && s.Tree.Node(node).Kind != tree.KindFile {
					continue
				}
			}
			if t, ok := s.target(path); ok {
				out = append(out, t)
			}
		}
	}
	slices.SortFunc(out, func(a, b finding.Target) int { return cmp.Compare(b.Bytes, a.Bytes) })
	return out
}

func rootOwned(path string) bool {
	fi, err := os.Lstat(path)
	if err != nil {
		return false
	}
	st, ok := fi.Sys().(*syscall.Stat_t)
	return ok && st.Uid == 0
}

type info struct{ id, name, version, exec string }

type cacheKey struct {
	path  string
	mtime time.Time
	size  int64
	dev   uint64
	ino   uint64
}

var infoCache = newBundleInfoCache(1024)

// readInfo reads a bundle's Info.plist (iOS apps keep theirs in WrappedBundle),
// remembered while the file stays the same.
func readInfo(ctx context.Context, env sys.Env, bundle string) (info, error) {
	var p string
	var fi os.FileInfo
	var err error
	for _, c := range []string{filepath.Join(bundle, "Contents", "Info.plist"), filepath.Join(bundle, "WrappedBundle", "Info.plist")} {
		if fi, err = os.Stat(c); err == nil {
			p = c
			break
		}
	}
	if p == "" {
		return info{}, err
	}
	key := cacheKey{path: p, mtime: fi.ModTime(), size: fi.Size()}
	if st, ok := fi.Sys().(*syscall.Stat_t); ok {
		key.dev, key.ino = uint64(st.Dev), st.Ino
	}
	if v, ok := infoCache.load(key); ok {
		return v, nil
	}
	m, err := plist.Strings(ctx, env, p, "CFBundleIdentifier", "CFBundleName", "CFBundleDisplayName", "CFBundleShortVersionString", "CFBundleExecutable")
	if err != nil {
		return info{}, err
	}
	in := info{id: m["CFBundleIdentifier"], name: cmp.Or(m["CFBundleDisplayName"], m["CFBundleName"], strings.TrimSuffix(filepath.Base(bundle), ".app")),
		version: m["CFBundleShortVersionString"], exec: m["CFBundleExecutable"]}
	infoCache.store(key, in)
	return in, nil
}
