package clean

import (
	"context"
	"encoding/hex"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
)

const deleteStagePrefix = ".ebb-delete-"
const stagedDeleteExplanation = "This is inside a folder an earlier cleanup could not finish removing. Select that whole folder instead."
const remainderTrashNote = "An earlier cleanup could not finish removing this, so it goes to the Trash. Empty the Trash to free the space."

func isDeleteStageName(name string) bool {
	id, ok := strings.CutPrefix(strings.ToLower(name), deleteStagePrefix)
	if !ok || len(id) != 12 {
		return false
	}
	_, err := hex.DecodeString(id)
	return err == nil
}

func isDeleteRemainder(path string) bool {
	return isDeleteStageName(filepath.Base(path)) && !isDeleteStagePath(filepath.Dir(path))
}

func isDeleteStagePath(path string) bool {
	for part := range strings.SplitSeq(path, string(os.PathSeparator)) {
		if isDeleteStageName(part) {
			return true
		}
	}
	return false
}

func (e *Executor) deleteReviewed(ctx context.Context, parent *os.Root, dir, name string, it Item, op *Op) error {
	if isDeleteStagePath(filepath.Join(dir, name)) {
		return refuse("%s", stagedDeleteExplanation)
	}
	folder, err := parent.Open(".")
	if err != nil {
		return err
	}
	defer folder.Close()
	fd := int(folder.Fd())
	stage := deleteStagePrefix + newID()
	stagePath := filepath.Join(dir, stage)
	if err := ctx.Err(); err != nil {
		return err
	}
	if err := e.Log.startDeletion(*op, stagePath, it); err != nil {
		return fmt.Errorf("could not record this deletion before removing it: %w", err)
	}
	if err := ctx.Err(); err != nil {
		return err
	}
	if err := renameNoReplaceAt(fd, name, stage); err != nil {
		return fmt.Errorf("could not set aside the reviewed item: %w", err)
	}
	moved, err := parent.Lstat(stage)
	if err != nil || !same(moved, it) {
		if err == nil && renameNoReplaceAt(fd, stage, name) != nil {
			op.RetainedPath = stagePath
		}
		return refuse("changed while being removed")
	}
	err = parent.RemoveAll(stage)
	if errors.Is(err, fs.ErrPermission) && unlockFolders(parent, stage) == nil {
		err = parent.RemoveAll(stage)
	}
	if err != nil {
		// The original name may be in use again. Keep the remainder in place
		// and record its location when it cannot be moved back safely.
		if info, lookup := parent.Lstat(stage); lookup == nil && same(info, it) {
			if err := renameNoReplaceAt(fd, stage, name); err != nil {
				op.RetainedPath = stagePath
			}
		}
		var pathError *os.PathError
		if errors.As(err, &pathError) {
			err = pathError.Err
		}
		return fmt.Errorf("could not remove all of it: %w", err)
	}
	return nil
}

// unlockFolders gives the owner full access to every folder in the tree at
// name. Go, dotslash and Hugo keep cache folders read-only, and an entry can
// only be removed from a folder its owner may write to.
func unlockFolders(parent *os.Root, name string) error {
	tree, err := parent.OpenRoot(name)
	if err != nil {
		return err
	}
	defer tree.Close()
	return fs.WalkDir(tree.FS(), ".", func(path string, entry fs.DirEntry, _ error) error {
		if entry == nil || !entry.IsDir() {
			return nil
		}
		if info, err := entry.Info(); err == nil && info.Mode().Perm()&0o700 != 0o700 {
			return tree.Chmod(path, info.Mode().Perm()|0o700)
		}
		return nil
	})
}
