package clean

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"

	"github.com/doguyilmaz/ebb/internal/sys"
)

// Undo puts a trashed item back where it was.
func Undo(env sys.Env, l *OpLog, opID string) error {
	_, err := Restore(env, l, opID)
	return err
}

// Restore returns the completed filesystem operation even if its receipt
// cannot be appended. A zero operation means no file was put back.
func Restore(env sys.Env, l *OpLog, opID string) (Op, error) {
	ops, err := l.List(0)
	if err != nil {
		return Op{}, err
	}
	for _, op := range ops {
		if op.ID != opID {
			continue
		}
		if op.Action != "trash" || op.Result != "done" || op.TrashURL == "" {
			return Op{}, errors.New("only items moved to the Trash can be put back")
		}
		if op.TrashIdentity == "" {
			return Op{}, errors.New("this older receipt has no file identity; restore the item from the Trash in Finder")
		}
		if _, err := os.Lstat(op.Path); err == nil {
			return Op{}, fmt.Errorf("something is already at %s", op.Path)
		} else if !errors.Is(err, os.ErrNotExist) {
			return Op{}, err
		}
		identity, err := trashIdentity(op.TrashURL)
		if err != nil {
			return Op{}, errors.New("the item is no longer in the Trash")
		}
		if identity != op.TrashIdentity {
			return Op{}, errors.New("the Trash item has changed since this receipt was recorded; inspect it in Finder")
		}
		if err := os.MkdirAll(filepath.Dir(op.Path), 0o755); err != nil {
			return Op{}, err
		}
		if err := renameNoReplace(op.TrashURL, op.Path); err != nil {
			return Op{}, err
		}
		restored := Op{ID: "undo-" + op.ID, PlanID: op.PlanID, Path: op.Path, Action: "undo", Time: env.Now(), Bytes: op.Bytes, Result: "done", AppContext: op.AppContext, DuplicateReview: op.DuplicateReview}
		if err := l.Append(restored); err != nil {
			restored.LogError = err.Error()
			return restored, &RestoreReceiptError{Operation: restored, Cause: err}
		}
		return restored, nil
	}
	return Op{}, fmt.Errorf("no operation %q", opID)
}
