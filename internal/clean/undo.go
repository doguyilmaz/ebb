package clean

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"

	"github.com/doguyilmaz/ebb/internal/sys"
)

var ErrReceiptChanged = errors.New("the cleanup record changed; refresh history before restoring")

var errRestoreParentUnavailable = errors.New("ebb couldn’t verify the original folder. Reconnect the original location or open the Trash in Finder")

// Undo puts a trashed item back where it was.
func Undo(env sys.Env, l *OpLog, opID string) error {
	_, err := Restore(env, l, opID)
	return err
}

// Restore returns the completed filesystem operation even if its receipt
// cannot be appended. A zero operation means no file was put back.
func Restore(env sys.Env, l *OpLog, opID string) (Op, error) {
	return RestoreReviewed(env, l, opID, nil)
}

// RestoreReviewed uses only the saved receipt for filesystem operations.
func RestoreReviewed(env sys.Env, l *OpLog, opID string, expected *Op) (Op, error) {
	op, headID, err := l.restoreRecord(opID)
	if err != nil {
		return Op{}, err
	}
	if expected != nil && (expected.ID != op.ID || expected.PlanID == "" || expected.PlanID != op.PlanID ||
		expected.Path != op.Path || expected.Bytes != op.Bytes || expected.TrashURL != op.TrashURL ||
		expected.TrashIdentity != op.TrashIdentity || !expected.Time.Equal(op.Time) ||
		expected.Action != op.Action || expected.Result != op.Result || op.LogError != "" || op.Error != "") {
		return Op{}, ErrReceiptChanged
	}
	if op.Action != "trash" || op.Result != "done" || op.TrashURL == "" {
		return Op{}, errors.New("only items moved to the Trash can be put back")
	}
	if op.TrashIdentity == "" {
		return Op{}, errors.New("this older receipt has no file identity; restore the item from the Trash in Finder")
	}
	if err := putBack(env, op); err != nil {
		return Op{}, err
	}
	restored := Op{ID: "undo-" + op.ID, PlanID: op.PlanID, Path: op.Path, Action: "undo", Time: env.Now(), Bytes: op.Bytes, Result: "done", AppContext: op.AppContext, DuplicateReview: op.DuplicateReview}
	if err := l.Append(restored); err != nil {
		restored.LogError = err.Error()
		return restored, &RestoreReceiptError{Operation: restored, PreviousID: headID, Cause: err}
	}
	return restored, nil
}

func putBack(env sys.Env, op Op) error {
	var home string
	if sys.Sandboxed(env) {
		resolved, err := filepath.EvalSymlinks(env.Home())
		if err != nil {
			return errRestoreParentUnavailable
		}
		home = resolved
	}
	destination, err := openRestoreParent(op.Path, home)
	if err != nil {
		return errRestoreParentUnavailable
	}
	defer destination.Close()
	to, err := destination.Open(".")
	if err != nil {
		return errRestoreParentUnavailable
	}
	defer to.Close()
	parentInfo, err := to.Stat()
	if err != nil {
		return errRestoreParentUnavailable
	}
	identity, err := identityForInfo(parentInfo)
	if err != nil || op.RestoreParentIdentity != "" && identity != op.RestoreParentIdentity {
		return errRestoreParentUnavailable
	}
	name := filepath.Base(op.Path)
	if _, err := destination.Lstat(name); err == nil {
		return fmt.Errorf("something is already at %s", op.Path)
	} else if !errors.Is(err, os.ErrNotExist) {
		return err
	}

	source, err := openRestoreParent(op.TrashURL, home)
	if err != nil {
		return errors.New("the item is no longer in the Trash")
	}
	defer source.Close()
	from, err := source.Open(".")
	if err != nil {
		return errors.New("the Trash folder could not be opened")
	}
	defer from.Close()
	trashName := filepath.Base(op.TrashURL)
	info, err := source.Lstat(trashName)
	if err != nil {
		return errors.New("the item is no longer in the Trash")
	}
	if identity, err := identityForInfo(info); err != nil || identity != op.TrashIdentity {
		return errors.New("the Trash item has changed since this receipt was recorded; inspect it in Finder")
	}
	current, err := os.Stat(filepath.Dir(op.Path))
	if err != nil || !os.SameFile(parentInfo, current) {
		return errRestoreParentUnavailable
	}
	err = renameNoReplaceBetween(int(from.Fd()), trashName, int(to.Fd()), name)
	if errors.Is(err, os.ErrExist) {
		return fmt.Errorf("something is already at %s", op.Path)
	}
	return err
}

func openRestoreParent(path, sandboxHome string) (*os.Root, error) {
	parent := filepath.Dir(path)
	if !filepath.IsAbs(path) || filepath.Clean(path) != path || parent == path {
		return nil, os.ErrInvalid
	}
	resolved, err := filepath.EvalSymlinks(parent)
	if err != nil {
		return nil, err
	}
	if sandboxHome == "" {
		return os.OpenRoot(resolved)
	}
	relative, err := filepath.Rel(canonical(sandboxHome), canonical(resolved))
	if err != nil || !filepath.IsLocal(relative) {
		return nil, os.ErrPermission
	}
	home, err := os.OpenRoot(sandboxHome)
	if err != nil {
		return nil, err
	}
	defer home.Close()
	return home.OpenRoot(relative)
}
