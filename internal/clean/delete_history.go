package clean

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"syscall"

	"github.com/doguyilmaz/ebb/internal/sys"
)

// An intent is recorded before the reviewed item is set aside. It is only
// evidence for history. Opening one never resumes or restores a deletion.
type pendingDeletion struct {
	Operation Op     `json:"operation"`
	Stage     string `json:"stage"`
	Device    int64  `json:"device"`
	Inode     uint64 `json:"inode"`
}

func (l *OpLog) pendingDeletionPath() string {
	return filepath.Join(filepath.Dir(l.path), "pending-deletion.json")
}

func (l *OpLog) HasPendingDeletion() bool {
	_, err := os.Lstat(l.pendingDeletionPath())
	return !errors.Is(err, os.ErrNotExist)
}

func (l *OpLog) startDeletion(op Op, stage string, it Item) error {
	path := l.pendingDeletionPath()
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return err
	}
	file, err := os.CreateTemp(dir, ".pending-deletion-*")
	if err != nil {
		return err
	}
	defer os.Remove(file.Name())
	intent := pendingDeletion{Operation: op, Stage: stage, Device: it.Dev, Inode: it.Ino}
	if err := errors.Join(json.NewEncoder(file).Encode(intent), file.Close()); err != nil {
		return err
	}
	// The rename publishes the complete record before the reviewed file moves.
	// Like ordinary history, this handles process exit without flushing the
	// disk for every item. Power-loss recovery is outside this guarantee.
	return os.Rename(file.Name(), path)
}

func (l *OpLog) clearPendingDeletion() error {
	err := os.Remove(l.pendingDeletionPath())
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	return err
}

// RecordInterruptedDeletion requires the app's operation lease. A saved
// terminal receipt supersedes its intent, including after a restart between
// appending the receipt and clearing the intent.
func (l *OpLog) RecordInterruptedDeletion() error {
	data, err := sys.ReadSmall(l.pendingDeletionPath(), 64<<10)
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		return err
	}
	var pending pendingDeletion
	if err := json.Unmarshal(data, &pending); err != nil {
		return err
	}
	op := pending.Operation
	if op.ID == "" || op.Action != "delete" || !filepath.IsAbs(op.Path) || !filepath.IsAbs(pending.Stage) ||
		filepath.Clean(pending.Stage) != pending.Stage || !isDeleteStageName(filepath.Base(pending.Stage)) || pending.Inode == 0 {
		return errors.New("invalid pending deletion record")
	}
	// An unsaved operation may predate other history written by an older ebb.
	// This read only occurs when an intent survived the process that made it.
	if err := l.discardIncompleteRecord(); err != nil {
		return err
	}
	ops, err := l.List(0)
	if err != nil {
		return err
	}
	for _, saved := range ops {
		if saved.ID == op.ID && saved.PlanID == op.PlanID && saved.Action == "delete" && saved.Path == op.Path {
			return l.clearPendingDeletion()
		}
	}
	op.Result = "failed"
	op.Error = "Cleanup was interrupted before its outcome could be saved. Check the original location."
	op.RetainedPath = ""
	if info, err := os.Lstat(pending.Stage); err == nil && same(info, Item{Dev: pending.Device, Ino: pending.Inode}) {
		op.RetainedPath = pending.Stage
		op.Error = "Cleanup was interrupted. The remaining item is at the recorded location."
	}
	if err := l.Append(op); err != nil {
		return fmt.Errorf("record interrupted cleanup: %w", err)
	}
	return l.clearPendingDeletion()
}

// An interrupted append (for example when the disk fills up) can leave part
// of a record after the last newline. Keep the same committed boundary as
// the paged reader before appending the recovered receipt.
func (l *OpLog) discardIncompleteRecord() error {
	l.mu.Lock()
	defer l.mu.Unlock()
	file, err := os.OpenFile(l.path, os.O_RDWR|syscall.O_NOFOLLOW|syscall.O_NONBLOCK, 0)
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		return err
	}
	defer file.Close()
	info, err := file.Stat()
	if err != nil {
		return err
	}
	stat, ok := info.Sys().(*syscall.Stat_t)
	if !info.Mode().IsRegular() || !ok || stat.Nlink != 1 || int(stat.Uid) != os.Geteuid() {
		return errors.New("cleanup history must be a regular file owned by this user")
	}
	head, err := committedOpHead(file, info.Size())
	if err != nil || head == info.Size() {
		return err
	}
	return file.Truncate(head)
}

// Early releases recorded their relative staging name in the RemoveAll error.
// Recover just that exact format, without interpreting arbitrary error text as
// a path or changing the original history record.
func (op *Op) readLegacyRetainedPath() {
	if op.RetainedPath != "" || op.Action != "delete" || op.Result != "failed" || !filepath.IsAbs(op.Path) {
		return
	}
	message, ok := strings.CutPrefix(op.Error, "RemoveAll ")
	if !ok {
		return
	}
	name, _, ok := strings.Cut(message, ": ")
	if ok && isDeleteStageName(name) {
		op.RetainedPath = filepath.Join(filepath.Dir(op.Path), name)
	}
}
