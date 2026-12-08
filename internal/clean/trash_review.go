package clean

import (
	"context"
	"crypto/sha256"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path"
	"path/filepath"
	"strings"
	"syscall"

	"github.com/doguyilmaz/ebb/internal/dupes"
)

type trashReview struct {
	digest   [sha256.Size]byte
	topLevel int
	kept     map[string]string
}

// TrashReviewEntry describes one recorded entry directly inside the Trash.
// A folder stands for its whole checked subtree.
type TrashReviewEntry struct {
	Name       string `json:"name"`
	Folder     bool   `json:"folder"`
	KeptReason string `json:"keptReason,omitempty"`
}

type trashEntry struct {
	name string
	info fs.FileInfo
}

func prepareTrashReview(ctx context.Context, displayDir, path string, info fs.FileInfo, guard Guard) (trashReview, []TrashReviewEntry, error) {
	if !info.IsDir() {
		return trashReview{}, nil, errors.New("Trash must be a directory")
	}
	parent, err := filepath.EvalSymlinks(filepath.Dir(path))
	if err != nil {
		return trashReview{}, nil, err
	}
	path = filepath.Join(parent, filepath.Base(path))
	if err := checkTrashStorage(ctx, path); err != nil {
		return trashReview{}, nil, err
	}
	root, err := os.OpenRoot(path)
	if err != nil {
		return trashReview{}, nil, err
	}
	defer root.Close()
	protection := trashProtectionCheck(guard, displayDir, path, reviewedTrashChildCheck(guard, displayDir))
	var contents []TrashReviewEntry
	review, err := inspectTrash(ctx, root, info, func(entry trashEntry) {
		// WalkDir visits every branch before the next top-level entry.
		if !strings.Contains(entry.name, "/") {
			contents = append(contents, TrashReviewEntry{Name: entry.name, Folder: entry.info.IsDir()})
		}
		branch := &contents[len(contents)-1]
		if branch.KeptReason == "" {
			if err := protection(entry.name); err != nil {
				branch.KeptReason = err.Error()
			}
		}
	})
	if err != nil {
		return trashReview{}, nil, err
	}
	for _, entry := range contents {
		if entry.KeptReason != "" {
			if review.kept == nil {
				review.kept = make(map[string]string)
			}
			review.kept[entry.Name] = entry.KeptReason
		}
	}
	return review, contents, nil
}

// Only the digest and the top-level review scope are retained in a plan.
func inspectTrash(ctx context.Context, root *os.Root, expected fs.FileInfo, collect func(trashEntry)) (trashReview, error) {
	var review trashReview
	start, err := root.Lstat(".")
	if err != nil {
		return review, err
	}
	if !sameTrashVersion(start, expected) {
		return review, errors.New("Trash directory changed")
	}
	rootStat, ok := start.Sys().(*syscall.Stat_t)
	if !ok || offlineTrashEntry(rootStat) {
		return review, errors.New("Trash identity is unavailable")
	}
	hash := sha256.New()
	var record [8 * 8]byte
	err = fs.WalkDir(root.FS(), ".", func(path string, entry fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if err := ctx.Err(); err != nil {
			return err
		}
		if path == "." {
			return nil
		}
		// Root.FS already captures the entry metadata from its open
		// parent directory. Reuse it without another lookup of the path.
		info, err := entry.Info()
		if err != nil {
			return err
		}
		stat, ok := info.Sys().(*syscall.Stat_t)
		if !ok || stat.Dev != rootStat.Dev || info.Mode().Type() != entry.Type() || offlineTrashEntry(stat) {
			return errors.New("Trash contains an entry on a different or unverifiable filesystem")
		}
		binary.LittleEndian.PutUint64(record[0:8], uint64(len(path)))
		binary.LittleEndian.PutUint64(record[8:16], stat.Ino)
		binary.LittleEndian.PutUint64(record[16:24], uint64(info.Mode()))
		binary.LittleEndian.PutUint64(record[24:32], uint64(info.Size()))
		binary.LittleEndian.PutUint64(record[32:40], uint64(info.ModTime().UnixNano()))
		binary.LittleEndian.PutUint64(record[40:48], uint64(stat.Uid))
		binary.LittleEndian.PutUint64(record[48:56], uint64(stat.Gid))
		version, _ := dupes.StampOf(info)
		binary.LittleEndian.PutUint64(record[56:64], uint64(version.Changed))
		hash.Write(record[:])
		hash.Write([]byte(path))
		if !strings.Contains(path, "/") {
			review.topLevel++
		}
		if collect != nil {
			collect(trashEntry{name: path, info: info})
		}
		return nil
	})
	if err != nil {
		return trashReview{}, err
	}
	end, err := root.Lstat(".")
	if err != nil || !sameTrashVersion(start, end) {
		return trashReview{}, errors.New("Trash directory changed")
	}
	copy(review.digest[:], hash.Sum(nil))
	return review, nil
}

func sameTrashVersion(a, b fs.FileInfo) bool {
	return os.SameFile(a, b) && a.Mode() == b.Mode() && a.Size() == b.Size() && a.ModTime().Equal(b.ModTime())
}

func (e *Executor) emptyReviewedTrash(ctx context.Context, parent *os.Root, name string, expected fs.FileInfo, item Item, outcome *TrashOutcome) error {
	if item.trashReview == nil || !expected.IsDir() {
		return refuse("Trash contents could not be checked. Prepare a new review.")
	}
	realDir := filepath.Join(parent.Name(), name)
	if err := checkTrashStorage(ctx, realDir); err != nil {
		return refuse("Trash storage is unavailable. Review the Trash again.")
	}
	root, err := parent.OpenRoot(name)
	if err != nil {
		return refuse("Trash contents could not be checked. Prepare a new review.")
	}
	defer root.Close()
	var entries []trashEntry
	current, err := inspectTrash(ctx, root, expected, func(entry trashEntry) { entries = append(entries, entry) })
	if ctx.Err() != nil {
		return ctx.Err()
	}
	reached, pathErr := os.Lstat(realDir)
	if err != nil || current.digest != item.trashReview.digest || current.topLevel != item.trashReview.topLevel ||
		pathErr != nil || !sameTrashVersion(reached, expected) {
		return refuse("Trash contents changed after this review was prepared. Review the Trash again.")
	}
	return e.removeReviewedTrashEntries(ctx, root, item.Path, realDir, entries, item.trashReview.kept, outcome)
}

func (e *Executor) removeReviewedTrashEntries(ctx context.Context, root *os.Root, displayDir, realDir string, entries []trashEntry, kept map[string]string, outcome *TrashOutcome) error {
	// inspectTrash already enumerated the descendants. The branch check
	// below tests their names without walking the directory a second time.
	protection := trashProtectionCheck(e.Guard, displayDir, realDir, func(path string) error {
		return e.Guard.check(ctx, path, false)
	})
	var firstError error
	// WalkDir emits parent directories before their children. Process one
	// top-level branch at a time, removing each child before its directory.
	for start, index := 0, 0; start < len(entries); index++ {
		if err := ctx.Err(); err != nil {
			return err
		}
		end := start + 1
		for end < len(entries) && strings.Contains(entries[end].name, "/") {
			end++
		}
		branch := entries[start:end]
		start = end
		if reason := kept[branch[0].name]; reason != "" {
			outcome.set(index, trashKept, reason, 0)
			continue
		}
		if err := checkTrashBranchProtection(branch, protection); err != nil {
			if firstError == nil {
				firstError = err
			}
			outcome.set(index, trashKept, err.Error(), 0)
			continue
		}
		removed, err := removeTrashBranch(ctx, root, branch)
		if err != nil {
			if firstError == nil {
				firstError = err
			}
			if removed > 0 || ctx.Err() == nil {
				outcome.set(index, trashIncomplete, err.Error(), removed)
			}
			if ctx.Err() != nil {
				return err
			}
			continue
		}
		outcome.set(index, trashRemoved, "", 0)
	}
	if firstError != nil {
		return firstError
	}
	folder, err := root.Open(".")
	if err != nil {
		return err
	}
	defer folder.Close()
	remaining := 0
	for {
		if err := ctx.Err(); err != nil {
			return err
		}
		names, err := folder.Readdirnames(128)
		for _, name := range names {
			if _, expected := kept[name]; !expected {
				return errors.New("new items are still in Trash")
			}
			remaining++
		}
		if errors.Is(err, io.EOF) {
			break
		}
		if err != nil {
			return err
		}
	}
	if remaining != len(kept) {
		return errors.New("the items staying in Trash changed during cleanup")
	}
	return nil
}

func checkTrashBranchProtection(branch []trashEntry, check func(string) error) error {
	for _, entry := range branch {
		if err := check(entry.name); err != nil {
			return err
		}
	}
	return nil
}

func trashProtectionCheck(guard Guard, displayDir, realDir string, topLevelCheck func(string) error) func(string) error {
	rules := NewProtectionRules(guard.Home, guard.Protect)
	resolvedRules := NewProtectionRules(guard.resolved().Home, guard.Protect)
	return func(name string) error {
		if !strings.Contains(name, "/") {
			return topLevelCheck(filepath.Join(displayDir, name))
		}
		if len(rules) == 0 {
			return nil
		}
		match := rules.Match(filepath.Join(displayDir, name))
		if match.Pattern == "" {
			match = resolvedRules.Match(filepath.Join(realDir, name))
		}
		if match.Pattern != "" {
			return fmt.Errorf("kept %q on the protect list (%s)", name, match.Pattern)
		}
		return nil
	}
}

// All reviewed children share a parent and the same checked storage. Reuse
// ancestors and protected folder identities while preparing the review. The
// executor runs Guard.Check again against the live directories.
func reviewedTrashChildCheck(guard Guard, displayDir string) func(string) error {
	// Use the same resolution as Guard.Check. The scan may address the same
	// folder through the data-volume mount, whose ancestors differ.
	realDir, err := filepath.EvalSymlinks(displayDir)
	if err != nil {
		return func(path string) error { return guard.check(context.Background(), path, false) }
	}
	resolved := guard.resolved()
	displayNames, resolvedNames := guard.nameRules(), resolved.nameRules()
	identities := resolved.identityRules()
	ancestors := make(map[string]fileID)
	for dir := realDir; ; dir = filepath.Dir(dir) {
		if id, ok := idOf(dir, true); ok {
			ancestors[dir] = id
		}
		if dir == "/" {
			break
		}
	}
	lookup := func(path string, follow bool) (fileID, bool) {
		if follow {
			id, ok := ancestors[path]
			return id, ok
		}
		return idOf(path, false)
	}
	return func(path string) error {
		if err := displayNames.check(path); err != nil {
			return err
		}
		resolvedPath := filepath.Join(realDir, filepath.Base(path))
		if err := resolvedNames.check(resolvedPath); err != nil {
			return err
		}
		return identities.check(resolvedPath, lookup)
	}
}

func removeTrashBranch(ctx context.Context, root *os.Root, branch []trashEntry) (removed int, err error) {
	// Folders this run made writable so their reviewed entries could go.
	unlocked := map[string]bool{}
	for i := len(branch) - 1; i >= 0; i-- {
		if err := ctx.Err(); err != nil {
			return removed, err
		}
		entry := branch[i]
		info, err := root.Lstat(entry.name)
		unchanged := err == nil && sameTrashVersion(info, entry.info)
		if err == nil && entry.info.IsDir() {
			// Removing reviewed children changes this directory's times.
			unchanged = os.SameFile(info, entry.info) && (unlocked[entry.name] || info.Mode() == entry.info.Mode())
		}
		if !unchanged {
			return removed, fmt.Errorf("kept %q because it changed", entry.name)
		}
		if stat, ok := info.Sys().(*syscall.Stat_t); !ok || offlineTrashEntry(stat) {
			return removed, fmt.Errorf("kept %q because its storage is unavailable", entry.name)
		}
		// Remove one reviewed name at a time. An added descendant keeps its
		// directory non-empty.
		err = root.Remove(entry.name)
		if folder := path.Dir(entry.name); errors.Is(err, fs.ErrPermission) && folder != "." && !unlocked[folder] {
			if held, statErr := root.Lstat(folder); statErr == nil && held.IsDir() && root.Chmod(folder, held.Mode().Perm()|0o700) == nil {
				unlocked[folder] = true
				err = root.Remove(entry.name)
			}
		}
		if err != nil {
			return removed, err
		}
		removed++
	}
	return removed, nil
}
