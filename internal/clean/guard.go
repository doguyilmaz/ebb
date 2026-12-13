// Package clean turns findings and chosen paths into a reviewed plan and
// carries it out, refusing anything that changed, is protected, or lies
// outside what was scanned.
package clean

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"syscall"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/storage"
	"github.com/doguyilmaz/ebb/internal/volume"
)

const dataVolume = "/System/Volumes/Data"

// Guard decides whether a path may be removed at all.
type Guard struct {
	Home    string
	Roots   []string // scanned roots; nothing outside them is touched
	Protect []string // the person's own globs (~ allowed)
	Keep    []string // ebb's own config and state: removing them would lift every protection
}

// subtrees are never touched, nor anything inside them.
var subtrees = []string{"/System", "/bin", "/sbin", "/usr", "/etc", "/private/etc", "/var/db", "/private/var/db",
	"/var/root", "/private/var/root", "/Library/Apple", "/Library/Keychains", "/Library/Security", "/cores"}

// canonical maps the data volume's real paths to the paths people see, so one
// list of protected locations covers both spellings.
func canonical(p string) string {
	if rest, ok := strings.CutPrefix(p, dataVolume+"/"); ok {
		return "/" + rest
	}
	if p == dataVolume {
		return "/"
	}
	return p
}

// isFile: the top-level rule guards folders like ~/Documents, not a download
// lying directly in the home folder. Anything unreadable counts as a folder.
func isFile(path string) bool {
	st, err := os.Lstat(path)
	return err == nil && !st.IsDir()
}

func within(p, root string) bool {
	if p == root || root == "/" {
		return true
	}
	rest, ok := strings.CutPrefix(p, strings.TrimSuffix(root, "/"))
	return ok && strings.HasPrefix(rest, "/")
}

// LocationReadReason describes only what the filesystem confirmed. An
// inaccessible entry may still exist on the disk or at the sync provider.
func LocationReadReason(err error) string {
	switch {
	case errors.Is(err, os.ErrPermission):
		return "access denied. Restore access to this location and review again"
	case errors.Is(err, syscall.ENOTDIR):
		return "a parent location is not a folder. Check the path and review again"
	case errors.Is(err, os.ErrNotExist):
		return "item not found at this location"
	case errors.Is(err, syscall.ESTALE), errors.Is(err, syscall.ENODEV), errors.Is(err, syscall.ENXIO),
		errors.Is(err, syscall.ENOTCONN), errors.Is(err, syscall.ETIMEDOUT):
		return "storage location unavailable. Check its connection and review again"
	default:
		return "could not verify this location. Check that it is accessible and review again"
	}
}

// Check returns why path must not be removed, or nil. APFS ignores case and
// Unicode normalization, and a symlinked parent sends a path elsewhere, so
// the check runs on the name as given (ignoring case and how letters are
// composed), on the path the OS will actually reach, and on the identity
// (device and inode) of the protected folders that exist.
func (g Guard) Check(path string) error {
	return g.CheckContext(context.Background(), path)
}

func (g Guard) CheckContext(ctx context.Context, path string) error {
	return g.check(ctx, path, true)
}

func (g Guard) check(ctx context.Context, path string, checkContents bool) error {
	if !filepath.IsAbs(path) || filepath.Clean(path) != path {
		return errors.New("not a plain absolute path")
	}
	names := g.nameRules()
	if err := names.check(path); err != nil {
		return err
	}
	dir, err := filepath.EvalSymlinks(filepath.Dir(path))
	if err != nil {
		return nil
	}
	resolved := filepath.Join(dir, filepath.Base(path))
	rg := g.resolved()
	resolvedNames := names
	if rg.Home != g.Home || !slices.Equal(rg.Roots, g.Roots) {
		resolvedNames = rg.nameRules()
	}
	if err := resolvedNames.check(resolved); err != nil {
		return err
	}
	if err := rg.checkIdentity(resolved); err != nil {
		return err
	}
	// Removing a directory entry writes to its parent filesystem, even
	// when the entry itself is a symbolic link.
	if volume.ReadOnlyAt(dir) {
		return errors.New("this disk is mounted read-only")
	}
	if !checkContents {
		return ctx.Err()
	}
	protection := LocationProtection{display: names.protect}
	if rg.Home != g.Home {
		protection.physical = resolvedNames.protect
	}
	return protection.checkContents(ctx, path, resolved, nil)
}

// resolved returns the guard with home and roots spelled as the OS resolves
// them, for comparing with resolved paths.
func (g Guard) resolved() Guard {
	r := Guard{Home: g.Home, Protect: g.Protect, Keep: g.Keep}
	if h, err := filepath.EvalSymlinks(g.Home); err == nil {
		r.Home = h
	}
	for _, root := range g.Roots {
		if x, err := filepath.EvalSymlinks(root); err == nil {
			root = x
		}
		r.Roots = append(r.Roots, root)
	}
	return r
}

var errProtectedCloud = errors.New("protected cloud location: removing synced files can also remove them from other devices")

// CloudLocations snapshots known cloud folders so matching rows needs no I/O.
// Guard also checks resolved paths and filesystem identity before cleanup.
type CloudLocations struct {
	roots            []string
	registered       []string
	registrationErr  error
	settingsPath     string
	uniformPrefix    string
	uniformProtected bool
}

func KnownCloudLocations(home string) CloudLocations {
	roots := storage.CloudProtectionRoots(home)
	for i, root := range roots {
		roots[i] = normalizedGuardPath(root)
	}
	registered, err := storage.DropboxFolders(context.Background(), home)
	if len(registered) > 0 {
		if resolved, resolveErr := filepath.EvalSymlinks(home); resolveErr == nil && resolved != home {
			for _, root := range registered {
				if relative, ok := strings.CutPrefix(root, home+"/"); ok {
					registered = append(registered, filepath.Join(resolved, relative))
				}
				if relative, ok := strings.CutPrefix(root, resolved+"/"); ok {
					registered = append(registered, filepath.Join(home, relative))
				}
			}
		}
	}
	for i, path := range registered {
		registered[i] = normalizedGuardPath(path)
	}
	locations := CloudLocations{roots: append(roots, registered...), registered: registered, registrationErr: err}
	if len(registered) > 0 {
		locations.settingsPath = normalizedGuardPath(filepath.Join(home, ".dropbox", "info.json"))
	}
	return locations
}

// ForDirectory caches the result for descendants when no cloud boundary can
// occur beneath this folder. Firmlink rows displayed elsewhere still take the
// full path check. The original matcher remains usable for every other path.
func (c CloudLocations) ForDirectory(dir string) CloudLocations {
	c.uniformPrefix = ""
	if !filepath.IsAbs(dir) || within(dataVolume, dir) {
		// A child can cross the alias from /System/Volumes/Data to /.
		return c
	}
	parent := normalizedGuardPath(dir)
	protected := c.containsNormalized(parent)
	if !protected && slices.ContainsFunc(c.roots, func(root string) bool { return within(root, parent) }) {
		return c
	}
	c.uniformPrefix = strings.TrimSuffix(dir, "/") + "/"
	c.uniformProtected = protected
	return c
}

func (c CloudLocations) Contains(path string) bool {
	if c.uniformPrefix != "" && strings.HasPrefix(path, c.uniformPrefix) && utf8.ValidString(path) && strings.IndexByte(path, 0) < 0 {
		return c.uniformProtected
	}
	return c.containsNormalized(normalizedGuardPath(path))
}

// ContainsRegisteredFolder identifies a whole folder that would take a
// configured sync root with it. Its ordinary siblings remain selectable.
func (c CloudLocations) ContainsRegisteredFolder(path string) bool {
	if len(c.registered) == 0 || (c.uniformPrefix != "" && strings.HasPrefix(path, c.uniformPrefix)) {
		return false
	}
	parent := normalizedGuardPath(path)
	return slices.ContainsFunc(c.registered, func(root string) bool { return root != parent && within(root, parent) })
}

// CheckReviewPath checks the displayed entry and its physical parent without
// following a leaf shortcut. Reuse the same account snapshot across a review.
func (c CloudLocations) CheckReviewPath(display, real string) error {
	if err := c.checkRegistered(display); err != nil || len(c.registered) == 0 {
		return err
	}
	dir, err := filepath.EvalSymlinks(filepath.Dir(real))
	if err != nil {
		return err
	}
	return c.checkRegistered(filepath.Join(dir, filepath.Base(real)))
}

func (c CloudLocations) checkRegistered(path string) error {
	if c.registrationErr != nil {
		return errors.New("could not verify Dropbox folder locations. Check the folders and ~/.dropbox/info.json before cleaning")
	}
	if len(c.registered) == 0 {
		return nil
	}
	p := normalizedGuardPath(path)
	if within(c.settingsPath, p) {
		return errors.New("contains Dropbox account settings used to protect synced folders")
	}
	for _, root := range c.registered {
		if within(p, root) || within(root, p) {
			return errProtectedCloud
		}
	}
	return nil
}

func (c CloudLocations) containsNormalized(path string) bool {
	return slices.ContainsFunc(c.roots, func(root string) bool { return within(path, root) })
}

func normalizedGuardPath(path string) string {
	path = canonical(path)
	for i := 0; i < len(path); i++ {
		if path[i] >= utf8.RuneSelf {
			return strings.ToLower(composed(path))
		}
	}
	return strings.ToLower(path)
}

func (g Guard) protectedLists() (subs, exact, tops []string) {
	home := g.Home
	subs = append(slices.Clone(subtrees), home+"/Library/Keychains")
	exact = []string{"/", "/Applications", "/Library", "/Users", "/Volumes", "/usr/local", "/opt", "/private", "/private/var",
		"/private/tmp", "/var", "/tmp", home, home + "/Library"}
	// Children of these are folders the system or the person relies on as a
	// whole (the data volume's hidden databases, mounted disks, homes).
	tops = []string{"/", dataVolume, home, "/Volumes", "/Users"}
	return
}

// TopFolders holds the locations whose direct child folders are kept whole.
type TopFolders struct {
	parents []string
	dir     string
	guarded bool
}

func (g Guard) TopFolders() TopFolders {
	_, _, tops := g.protectedLists()
	parents := make([]string, len(tops))
	for i, top := range tops {
		parents[i] = normalizedGuardPath(top)
	}
	return TopFolders{parents: parents}
}

func (t TopFolders) ForDirectory(dir string) TopFolders {
	t.dir = filepath.Clean(dir)
	t.guarded = slices.Contains(t.parents, normalizedGuardPath(t.dir))
	return t
}

func (t TopFolders) ContainsFolder(path string) bool {
	parent := filepath.Dir(path)
	if parent == t.dir {
		return t.guarded
	}
	return slices.Contains(t.parents, normalizedGuardPath(parent))
}

type guardNameRules struct {
	roots, subPaths, subs, exact, tops, keep []string
	cloud                                    CloudLocations
	protect                                  ProtectionRules
}

func (g Guard) nameRules() guardNameRules {
	normalize := func(paths []string) []string {
		result := make([]string, len(paths))
		for i, path := range paths {
			result[i] = strings.ToLower(composed(path))
		}
		return result
	}
	roots := make([]string, len(g.Roots))
	for i, root := range g.Roots {
		roots[i] = normalizedGuardPath(filepath.Clean(root))
	}
	keep := make([]string, len(g.Keep))
	for i, path := range g.Keep {
		keep[i] = normalizedGuardPath(filepath.Clean(path))
	}
	subs, exact, tops := g.protectedLists()
	return guardNameRules{
		roots: roots, subPaths: subs, subs: normalize(subs), exact: normalize(exact), tops: normalize(tops), keep: keep,
		cloud: KnownCloudLocations(g.Home), protect: NewProtectionRules(g.Home, g.Protect),
	}
}

func (r guardNameRules) check(path string) error {
	p := normalizedGuardPath(path)
	if !slices.ContainsFunc(r.roots, func(root string) bool { return within(p, root) }) {
		return errors.New("outside the scanned folders")
	}
	if err := r.cloud.checkRegistered(path); err != nil {
		return err
	}
	if r.cloud.containsNormalized(p) {
		return errProtectedCloud
	}
	for i, s := range r.subs {
		if within(p, s) && !within(p, "/usr/local") {
			return fmt.Errorf("protected system location (%s)", r.subPaths[i])
		}
	}
	if slices.Contains(r.exact, p) {
		return errors.New("protected folder")
	}
	parent := filepath.Dir(p)
	if slices.Contains(r.tops, parent) && !isFile(path) {
		return errors.New("top-level folder: remove what is inside it instead")
	}
	for _, k := range r.keep {
		if within(p, k) || within(k, p) {
			return errors.New("ebb's own settings and history")
		}
	}
	if match := r.protect.matchNormalized(p); match.Pattern != "" {
		if match.Contains {
			return fmt.Errorf("holds something on your protect list (%s)", match.Pattern)
		}
		return fmt.Errorf("on your protect list (%s)", match.Pattern)
	}
	return nil
}

// staticBase returns the literal path before the first wildcard segment.
func staticBase(pat string) (path string, literal bool) {
	var keep []string
	literal = true
	for _, seg := range strings.Split(pat, "/") {
		if !strings.ContainsAny(seg, "\\*?[{") {
			keep = append(keep, seg)
			continue
		}
		var name strings.Builder
		for i := 0; i < len(seg); i++ {
			if strings.ContainsRune("*?[{", rune(seg[i])) {
				literal = false
				break
			}
			if seg[i] == '\\' && i+1 < len(seg) && strings.ContainsRune("\\*?[]{}", rune(seg[i+1])) {
				i++
			}
			name.WriteByte(seg[i])
		}
		if !literal {
			break
		}
		keep = append(keep, name.String())
	}
	if b := strings.Join(keep, "/"); b != "" {
		return b, literal
	}
	return "/", false
}

type fileID struct {
	dev int64
	ino uint64
}

func idOf(path string, follow bool) (fileID, bool) {
	var st syscall.Stat_t
	stat := syscall.Lstat
	if follow {
		stat = syscall.Stat
	}
	if stat(path, &st) != nil {
		return fileID{}, false
	}
	return fileID{int64(st.Dev), st.Ino}, true
}

func ids(paths []string) map[fileID]string {
	out := map[fileID]string{}
	for _, p := range paths {
		if id, ok := idOf(p, true); ok {
			out[id] = p
		}
	}
	return out
}

// checkIdentity matches the resolved path and its ancestors against the
// protected folders by device and inode, which no spelling can evade.
func (g Guard) checkIdentity(resolved string) error {
	return g.identityRules().check(resolved, idOf)
}

type guardIdentityRules struct {
	subIDs, exactIDs, topIDs, rootIDs, cloudIDs map[fileID]string
	usrLocal                                    fileID
	inRoot                                      bool
}

func (g Guard) identityRules() guardIdentityRules {
	subs, exact, tops := g.protectedLists()
	usrLocal, _ := idOf("/usr/local", true)
	return guardIdentityRules{
		subIDs: ids(subs), exactIDs: ids(exact), topIDs: ids(tops), rootIDs: ids(g.Roots),
		cloudIDs: ids(storage.CloudProtectionRoots(g.Home)), usrLocal: usrLocal,
		inRoot: slices.ContainsFunc(g.Roots, func(r string) bool { return canonical(filepath.Clean(r)) == "/" }),
	}
}

func (r guardIdentityRules) check(resolved string, lookup func(string, bool) (fileID, bool)) error {
	leaf, known := lookup(resolved, false)
	if known {
		if _, hit := r.cloudIDs[leaf]; hit {
			return errProtectedCloud
		}
		if _, hit := r.exactIDs[leaf]; hit {
			return errors.New("protected folder")
		}
	}
	// The data volume is reached through firmlinks (/Users, /private) whose
	// parent chain runs over the system volume and never passes the root, and
	// both volumes report one device. For it the name check on the resolved
	// path, already done, is the whole answer; system locations have their
	// own protections and the system volume is read-only.
	inRoot := r.inRoot
	if known {
		// A scan never crosses into another disk, so neither does a cleanup:
		// a mounted volume reports its own device (the system and data
		// volumes of one Mac share theirs).
		deviceScanned := false
		for id := range r.rootIDs {
			if id.dev == leaf.dev {
				deviceScanned = true
				break
			}
		}
		if !deviceScanned {
			return errors.New("on another disk than the one scanned")
		}
		if !inRoot {
			_, inRoot = r.rootIDs[leaf]
		}
	}
	first := true
	subIDs := r.subIDs
	for dir := filepath.Dir(resolved); ; dir = filepath.Dir(dir) {
		id, ok := lookup(dir, true)
		if ok {
			if _, hit := r.cloudIDs[id]; hit {
				return errProtectedCloud
			}
			if _, hit := r.topIDs[id]; hit && first && !isFile(resolved) {
				return errors.New("top-level folder: remove what is inside it instead")
			}
			if id == r.usrLocal {
				subIDs = nil
			}
			if s, hit := subIDs[id]; hit {
				return fmt.Errorf("protected system location (%s)", s)
			}
			if _, hit := r.rootIDs[id]; hit {
				inRoot = true
			}
		}
		first = false
		if dir == "/" {
			break
		}
	}
	if !inRoot && len(r.rootIDs) > 0 {
		return errors.New("outside the scanned folders")
	}
	return nil
}
