package svc

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"os"
	"path/filepath"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

// Recover retries a retained definition/launch-state backup, without starting
// another replacement or relying on the engine's HTTP server being alive.
func (s Service) Recover(ctx context.Context) (string, error) {
	if sys.Sandboxed(s.Env) {
		return "", sys.ErrSandbox
	}
	return s.recover(ctx, &localTransitionControl{s: s})
}

func (s Service) recoveryBackup(ctx context.Context) (serviceBackup, error) {
	var backup serviceBackup
	named, err := os.Lstat(s.backupPath())
	if err != nil {
		return backup, err
	}
	if !named.Mode().IsRegular() || named.Mode().Perm()&0o077 != 0 || named.Size() > 2<<20 {
		return backup, errors.New("recovery backup must be a private regular file")
	}
	file, err := os.Open(s.backupPath())
	if err != nil {
		return backup, err
	}
	defer file.Close()
	opened, err := file.Stat()
	if err != nil || !os.SameFile(named, opened) {
		return backup, errors.New("recovery backup changed while opening")
	}
	data, err := io.ReadAll(io.LimitReader(file, (2<<20)+1))
	if err != nil {
		return backup, err
	}
	if len(data) > 2<<20 || json.Unmarshal(data, &backup) != nil || backup.ID == "" || !filepath.IsAbs(backup.Candidate.Exe) || len(backup.Candidate.Digest) != 64 || backup.Mode & ^uint32(0o777) != 0 || backup.Mode&0o022 != 0 {
		return backup, errors.New("recovery backup is invalid")
	}
	if backup.Loaded {
		defined, err := s.definitionProgram(ctx, backup.Definition)
		if !backup.Existed || err != nil || !sameExecutable(defined, backup.PreviousExe) {
			return backup, errors.New("the previous service definition cannot be restored automatically")
		}
	}
	return backup, nil
}

func (s Service) recover(ctx context.Context, control transitionControl) (note string, resultError error) {
	lease, err := s.claimTransition()
	if err != nil {
		return "", err
	}
	defer lease.Close()
	id := s.ChangeID
	if id == "" {
		id = state.NewToken()
	}
	progress := api.ServiceChange{ID: id, Action: "recover", Phase: "preparing", Started: time.Now()}
	if queued := s.ChangeStatus(); queued != nil && queued.ID == id {
		progress.Started, progress.Log = queued.Started, queued.Log
	}
	defer func() {
		progress.Finished = time.Now()
		if resultError != nil {
			progress.Phase, progress.Error = "failed", resultError.Error()
		}
		_ = state.SaveJSON(s.changePath(), progress)
	}()
	ctx, cancel := context.WithTimeout(ctx, 45*time.Second)
	defer cancel()
	backup, err := s.recoveryBackup(ctx)
	if err != nil {
		progress.Recovery = !os.IsNotExist(err)
		return "", err
	}
	progress.Recovery = true
	if err := state.SaveJSON(s.changePath(), progress); err != nil {
		return "", err
	}
	control.resume(backup)
	// Verify the original before disturbing a currently usable replacement.
	if backup.Loaded {
		if _, err := control.restoreCandidate(ctx, backup.PreviousExe); err != nil {
			return "", err
		}
	}
	target, err := control.inspect(ctx)
	if err != nil {
		return "", err
	}
	if target.Process.PID == os.Getpid() {
		return "", ErrExternalController
	}
	if s.ReviewToken != "" {
		review, err := s.review(ctx, "recover", control)
		if err != nil {
			return "", err
		}
		if !review.Available || review.Token != s.ReviewToken {
			return "", ErrReviewChanged
		}
	}
	ticket, err := control.prepare(ctx, target)
	if err != nil {
		return "", err
	}
	prepared := true
	defer func() {
		if prepared {
			abortContext, stop := context.WithTimeout(context.Background(), 3*time.Second)
			defer stop()
			_ = control.abort(abortContext, target, ticket)
		}
	}()
	if err := ctx.Err(); err != nil {
		return "", err
	}
	progress.Phase = "restoring"
	if err := state.SaveJSON(s.changePath(), progress); err != nil {
		return "", err
	}
	if err := control.commit(ctx, target, ticket); err != nil {
		return "", err
	}
	prepared = false
	if err := s.rollback(ctx, backup, control); err != nil {
		return "", err
	}
	progress.Phase, progress.Recovery = "complete", false
	return "Previous background service restored", nil
}
