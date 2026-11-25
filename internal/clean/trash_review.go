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
	"path/filepath"
	"strings"
	"syscall"

	"github.com/doguyilmaz/ebb/internal/dupes"
)

type trashReview struct {
	digest   [sha256.Size]byte
	topLevel int
}

type trashEntry struct {
	name string
	info fs.FileInfo
}

func prepareTrashReview(ctx context.Context, path string, info fs.FileInfo) (trashReview, error) {
	if !info.IsDir() {
		return trashReview{}, errors.New("Trash must be a directory")
	}
	parent, err := filepath.EvalSymlinks(filepath.Dir(path))
	if err != nil {
		return trashReview{}, err
	}
	path = filepath.Join(parent, filepath.Base(path))
	if err := checkTrashStorage(ctx, path); err != nil {
		return trashReview{}, err
	}
	root, err := os.OpenRoot(path)
	if err != nil {
		return trashReview{}, err
	}
	defer root.Close()
	return inspectTrash(ctx, root, info, nil)
}

// Keep only the fingerprint in the open plan. Execution can materialize the
// matched entries without retaining a second inventory for each pending plan.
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

func (e *Executor) emptyReviewedTrash(ctx context.Context, parent *os.Root, name string, expected fs.FileInfo, item Item) error {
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
	if err != nil || current != *item.trashReview || pathErr != nil || !sameTrashVersion(reached, expected) {
		return refuse("Trash contents changed after this review was prepared. Review the Trash again.")
	}
	return e.removeReviewedTrashEntries(ctx, root, item.Path, realDir, entries)
}

func (e *Executor) removeReviewedTrashEntries(ctx context.Context, root *os.Root, displayDir, realDir string, entries []trashEntry) error {
	rules := NewProtectionRules(e.Guard.Home, e.Guard.Protect)
	resolvedRules := NewProtectionRules(e.Guard.resolved().Home, e.Guard.Protect)
	var errs []error
	// WalkDir emits parent directories before their children. Process one
	// top-level branch at a time, removing each child before its directory.
	for start := 0; start < len(entries); {
		end := start + 1
		for end < len(entries) && strings.Contains(entries[end].name, "/") {
			end++
		}
		branch := entries[start:end]
		start = end
		if err := e.Guard.Check(filepath.Join(displayDir, branch[0].name)); err != nil {
			errs = append(errs, err)
			continue
		}
		if err := checkTrashBranchProtection(branch, displayDir, realDir, rules, resolvedRules); err != nil {
			errs = append(errs, err)
			continue
		}
		if err := removeTrashBranch(ctx, root, branch); err != nil {
			errs = append(errs, err)
			if ctx.Err() != nil {
				break
			}
		}
	}
	if err := errors.Join(errs...); err != nil {
		return err
	}
	folder, err := root.Open(".")
	if err != nil {
		return err
	}
	defer folder.Close()
	if _, err := folder.Readdirnames(1); errors.Is(err, io.EOF) {
		return nil
	} else if err != nil {
		return err
	}
	return errors.New("new items are still in Trash")
}

func checkTrashBranchProtection(branch []trashEntry, displayDir, realDir string, rules, resolvedRules ProtectionRules) error {
	if len(rules) != 0 {
		for _, entry := range branch {
			match := rules.Match(filepath.Join(displayDir, entry.name))
			if match.Pattern == "" {
				match = resolvedRules.Match(filepath.Join(realDir, entry.name))
			}
			if match.Pattern != "" {
				return fmt.Errorf("kept %q on the protect list (%s)", entry.name, match.Pattern)
			}
		}
	}
	return nil
}

func removeTrashBranch(ctx context.Context, root *os.Root, branch []trashEntry) error {
	for i := len(branch) - 1; i >= 0; i-- {
		if err := ctx.Err(); err != nil {
			return err
		}
		entry := branch[i]
		info, err := root.Lstat(entry.name)
		unchanged := err == nil && sameTrashVersion(info, entry.info)
		if err == nil && entry.info.IsDir() {
			// Removing reviewed children changes this directory's times.
			unchanged = os.SameFile(info, entry.info) && info.Mode() == entry.info.Mode()
		}
		if !unchanged {
			return fmt.Errorf("kept %q because it changed", entry.name)
		}
		if stat, ok := info.Sys().(*syscall.Stat_t); !ok || offlineTrashEntry(stat) {
			return fmt.Errorf("kept %q because its storage is unavailable", entry.name)
		}
		// Remove one reviewed name at a time. An added descendant keeps its
		// directory non-empty.
		if err := root.Remove(entry.name); err != nil {
			return err
		}
	}
	return nil
}
