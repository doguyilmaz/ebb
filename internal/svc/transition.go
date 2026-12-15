package svc

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

var (
	ErrChangeBusy         = errors.New("another task is running; try the service change after it finishes")
	ErrLegacyChange       = errors.New("this older background service cannot be changed automatically; stop it from its existing app or terminal first")
	ErrExternalController = errors.New("service changes must run from a separate ebb controller")
	ErrRecoveryRequired   = errors.New("the previous background-service change needs recovery before another change")
)

type serviceCandidate struct {
	api.ServiceCandidate
	Exe           string
	Digest        string
	MayBeInactive bool
}

type serviceTarget struct {
	Loaded  bool
	Exe     string
	Process sys.ProcessIdentity
	Serving bool
	Record  serviceRecord
}

type serviceBackup struct {
	ID          string           `json:"id"`
	Action      string           `json:"action"`
	Definition  []byte           `json:"definition"`
	PreviousExe string           `json:"previousExe"`
	Existed     bool             `json:"existed"`
	Mode        uint32           `json:"mode"`
	Wanted      bool             `json:"wanted"`
	Disabled    bool             `json:"disabled"`
	Loaded      bool             `json:"loaded"`
	Active      bool             `json:"active"`
	Candidate   serviceCandidate `json:"candidate"`
}

type transitionControl interface {
	candidate(context.Context) (serviceCandidate, error)
	inspect(context.Context) (serviceTarget, error)
	prepare(context.Context, serviceTarget) (string, error)
	abort(context.Context, serviceTarget, string) error
	commit(context.Context, serviceTarget, string) error
	stopped(context.Context, serviceTarget) error
	verify(context.Context, serviceCandidate) error
	restoreCandidate(context.Context, string) (serviceCandidate, error)
	safeToUnload(context.Context, serviceCandidate) error
	resume(serviceBackup)
}

func (s Service) changePath() string { return filepath.Join(s.StateDir, "service-change.json") }
func (s Service) backupPath() string { return filepath.Join(s.StateDir, "service-change-backup.json") }

func (s Service) ChangeStatus() *api.ServiceChange {
	var status api.ServiceChange
	if state.LoadJSON(s.changePath(), &status) != nil {
		return nil
	}
	if status.Phase != "complete" && status.Phase != "failed" && status.Phase != "restored" {
		// The public journal survives a controller crash. Only infer an
		// interruption while holding the same lock a live controller owns.
		if lease, err := state.TrySharedLease(filepath.Join(s.StateDir, state.ServiceTransitionLock)); err == nil {
			defer lease.Close()
			if state.LoadJSON(s.changePath(), &status) != nil {
				return nil
			}
			if status.Phase != "complete" && status.Phase != "failed" && status.Phase != "restored" {
				status.Phase, status.Error = "failed", "The service controller stopped before completing the change."
				_, err := os.Lstat(s.backupPath())
				status.Recovery = !os.IsNotExist(err)
			}
		}
	}
	return &status
}

func fileDigest(path string) (string, error) {
	f, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer f.Close()
	info, err := f.Stat()
	if err != nil {
		return "", err
	}
	if !info.Mode().IsRegular() || info.Mode()&0o111 == 0 || info.Size() > 256<<20 {
		return "", errors.New("service candidate must be a regular executable")
	}
	hash := sha256.New()
	if _, err := io.Copy(hash, io.LimitReader(f, 256<<20)); err != nil {
		return "", err
	}
	return hex.EncodeToString(hash.Sum(nil)), nil
}

func (b serviceBackup) recheck(ctx context.Context, path string) error {
	if digest, err := fileDigest(b.Candidate.Exe); err != nil || digest != b.Candidate.Digest {
		return errors.New("service candidate changed after verification")
	}
	if current, err := os.ReadFile(path); (b.Existed && (err != nil || !bytes.Equal(current, b.Definition))) || (!b.Existed && !os.IsNotExist(err)) {
		return errors.New("service definition changed during preparation")
	}
	return ctx.Err()
}

func (s Service) claimTransition() (*state.Lease, error) {
	if s.Env.OS() != "darwin" {
		return nil, ErrUnsupported
	}
	if filepath.Clean(s.StateDir) != filepath.Clean(sys.StateDir(s.Env)) {
		return nil, errors.New("service state directory does not match this home")
	}
	var lease *state.Lease
	var err error
	if s.TransitionFD != 0 {
		lease, err = state.AdoptExclusiveLease(filepath.Join(s.StateDir, state.ServiceTransitionLock), s.TransitionFD)
	} else {
		lease, err = state.TryLease(filepath.Join(s.StateDir, state.ServiceTransitionLock))
	}
	if errors.Is(err, state.ErrLeaseBusy) {
		return nil, ErrChangeBusy
	}
	return lease, err
}

func (s Service) transition(ctx context.Context, action string, control transitionControl) (note string, resultError error) {
	if action != "install" && action != "restart" && action != "uninstall" && action != "start" && action != "stop" {
		return "", errors.New("invalid service action")
	}
	lease, err := s.claimTransition()
	if err != nil {
		return "", err
	}
	defer lease.Close()
	if s.Automatic && s.Paused() {
		return "", ErrPaused
	}
	id := s.ChangeID
	if id == "" {
		id = state.NewToken()
	}
	progress := api.ServiceChange{ID: id, Action: action, Phase: "preparing", Started: time.Now()}
	if queued := s.ChangeStatus(); queued != nil && queued.ID == id {
		progress.Started, progress.Log = queued.Started, queued.Log
	}
	phase := func(value string) error { progress.Phase = value; return state.SaveJSON(s.changePath(), progress) }
	defer func() {
		progress.Finished = time.Now()
		if resultError != nil {
			progress.Error = resultError.Error()
			if progress.Phase != "restored" {
				progress.Phase = "failed"
			}
		}
		_ = state.SaveJSON(s.changePath(), progress)
	}()
	if _, err := os.Lstat(s.backupPath()); err == nil {
		progress.Recovery = true
		return "", ErrRecoveryRequired
	} else if !os.IsNotExist(err) {
		return "", err
	}
	if err := phase("preparing"); err != nil {
		return "", err
	}
	ctx, cancel := context.WithTimeout(ctx, 45*time.Second)
	defer cancel()
	candidate, err := control.candidate(ctx)
	if err != nil {
		return "", err
	}
	path, definition := s.Definition()
	backup := serviceBackup{ID: id, Action: action, Wanted: s.Wanted(), Candidate: candidate}
	disabled, err := s.Env.Run(ctx, "", "launchctl", "print-disabled", s.domain())
	if err != nil {
		return "", errors.New("background service login preference could not be read")
	}
	backup.Disabled = disabledLine.Match(disabled)
	if action == "restart" && backup.Disabled {
		return "", errors.New("the background service is turned off in Login Items; turn it on before restarting")
	}
	if info, err := os.Lstat(path); err == nil {
		if !info.Mode().IsRegular() || info.Mode()&0o022 != 0 || info.Size() > 1<<20 {
			return "", errors.New("existing service definition must be a regular, non-writable-by-others plist")
		}
		data, err := os.ReadFile(path)
		if err != nil {
			return "", err
		}
		backup.Existed, backup.Definition, backup.Mode = true, data, uint32(info.Mode().Perm())
	} else if !os.IsNotExist(err) {
		return "", err
	}
	sessionOnly := action == "start" || action == "stop"
	if sessionOnly && !backup.Existed {
		return "", errors.New("the background service is not installed; run ebb daemon install first")
	}
	target, err := control.inspect(ctx)
	if err != nil {
		return "", err
	}
	if target.Process.PID == os.Getpid() {
		return "", ErrExternalController
	}
	backup.Loaded = target.Loaded
	backup.Active = target.Process.PID > 0
	backup.PreviousExe = target.Exe
	if backup.PreviousExe == "" {
		backup.PreviousExe = program(backup.Definition)
	}
	if backup.Existed && target.Exe != "" {
		defined, err := s.definitionProgram(ctx, backup.Definition)
		if err != nil || !sameExecutable(defined, target.Exe) {
			return "", errors.New("the loaded service differs from its saved definition; repair it before changing it")
		}
	}
	if err := s.matchReview(action, candidate, target, backup.Definition, backup.Mode, backup.Existed, backup.Wanted, backup.Disabled, nil); err != nil {
		return "", err
	}
	if action == "start" {
		if err := backup.recheck(ctx, path); err != nil {
			return "", err
		}
		if err := s.startInstalled(ctx, control, backup, definition); err != nil {
			return "", err
		}
		return "", phase("complete")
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
	if action == "stop" {
		if err := phase("stopping"); err != nil {
			return "", err
		}
		current, err := control.inspect(ctx)
		if err != nil || current != target {
			return "", errors.New("the service changed before it could be stopped")
		}
		if err := backup.recheck(ctx, path); err != nil {
			return "", err
		}
		if err := s.stopInstalled(ctx, control, target, ticket); err != nil {
			return "", err
		}
		prepared = false
		return "", phase("complete")
	}
	if err := state.SaveJSON(s.backupPath(), backup); err != nil {
		return "", err
	}
	staged := ""
	if action != "uninstall" {
		if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
			_ = os.Remove(s.backupPath())
			return "", err
		}
		file, err := os.CreateTemp(filepath.Dir(path), ".ebb-service-*.plist")
		if err != nil {
			_ = os.Remove(s.backupPath())
			return "", err
		}
		staged = file.Name()
		file.Close()
		defer os.Remove(staged)
		if err := state.WriteAtomic(staged, []byte(definition), 0o644); err != nil {
			_ = os.Remove(s.backupPath())
			return "", err
		}
	}
	if err := backup.recheck(ctx, path); err != nil {
		_ = os.Remove(s.backupPath())
		return "", err
	}
	if err := phase("stopping"); err != nil {
		_ = os.Remove(s.backupPath())
		return "", err
	}
	// From here any failure restores the prior definition and launch state.
	defer func() {
		if resultError == nil {
			return
		}
		recovery, stop := context.WithTimeout(context.Background(), 20*time.Second)
		defer stop()
		_ = phase("restoring")
		if err := s.rollback(recovery, backup, control); err != nil {
			progress.Recovery = true
			resultError = errors.Join(resultError, fmt.Errorf("previous service could not be restored: %w", err))
		} else {
			progress.Phase = "restored"
		}
	}()
	if err := control.commit(ctx, target, ticket); err != nil {
		return "", err
	}
	prepared = false
	if err := ctx.Err(); err != nil {
		return "", err
	}
	if err := s.unload(ctx, control, target); err != nil {
		return "", err
	}
	if err := phase("installing"); err != nil {
		return "", err
	}
	if action == "uninstall" {
		if err := removeIfPresent(path); err != nil {
			return "", err
		}
		if err := removeIfPresent(wantedPath(s.StateDir)); err != nil {
			return "", err
		}
	} else {
		if err := os.Rename(staged, path); err != nil {
			return "", err
		}
		if err := state.WriteAtomic(wantedPath(s.StateDir), nil, 0o600); err != nil {
			return "", err
		}
		if _, err := s.Env.Run(ctx, "", "launchctl", "enable", s.job()); err != nil {
			return "", fmt.Errorf("enable service: %w", err)
		}
		if _, err := s.Env.Run(ctx, "", "launchctl", "bootstrap", s.domain(), path); err != nil {
			return "", fmt.Errorf("start replacement service: %w", err)
		}
		if err := phase("verifying"); err != nil {
			return "", err
		}
		if err := control.verify(ctx, candidate); err != nil {
			return "", err
		}
	}
	if err := removeIfPresent(s.pausePath()); err != nil {
		return "", err
	}
	if err := os.Remove(s.backupPath()); err != nil {
		return "", err
	}
	if err := phase("complete"); err != nil {
		return "", err
	}
	return "Background service " + action + " complete", nil
}

func (s Service) domain() string { return fmt.Sprintf("gui/%d", s.UID) }
func (s Service) job() string    { return s.domain() + "/" + Label }
func removeIfPresent(path string) error {
	err := os.Remove(path)
	if os.IsNotExist(err) {
		return nil
	}
	return err
}

func (s Service) rollback(ctx context.Context, backup serviceBackup, control transitionControl) error {
	var original serviceCandidate
	if backup.Loaded {
		var err error
		original, err = control.restoreCandidate(ctx, backup.PreviousExe)
		if err != nil {
			return err
		}
		original.MayBeInactive = !backup.Active
	}
	if err := control.safeToUnload(ctx, backup.Candidate); err != nil {
		return err
	}
	if current, err := control.inspect(ctx); err == nil && current.Loaded {
		if _, err := s.Env.Run(ctx, "", "launchctl", "bootout", s.job()); err != nil {
			return err
		}
		if err := control.stopped(ctx, current); err != nil {
			return err
		}
	} else if err != nil {
		return err
	}
	path, _ := s.Definition()
	if backup.Existed {
		if err := state.WriteAtomic(path, backup.Definition, os.FileMode(backup.Mode)); err != nil {
			return err
		}
	} else if err := removeIfPresent(path); err != nil {
		return err
	}
	if backup.Wanted {
		if err := state.WriteAtomic(wantedPath(s.StateDir), nil, 0o600); err != nil {
			return err
		}
	} else if err := removeIfPresent(wantedPath(s.StateDir)); err != nil {
		return err
	}
	// A disabled label cannot be bootstrapped. Restore its live job first,
	// then restore the saved Login Items choice even if verification fails.
	preference := "enable"
	if backup.Disabled && !backup.Loaded {
		preference = "disable"
	}
	if _, err := s.Env.Run(ctx, "", "launchctl", preference, s.job()); err != nil {
		return err
	}
	if backup.Loaded {
		_, restoreError := s.Env.Run(ctx, "", "launchctl", "bootstrap", s.domain(), path)
		if restoreError == nil {
			// A restored job may remain waiting behind a foreground engine.
			restoreError = control.verify(ctx, original)
		}
		if backup.Disabled {
			preferenceContext, stop := context.WithTimeout(context.WithoutCancel(ctx), 3*time.Second)
			_, preferenceError := s.Env.Run(preferenceContext, "", "launchctl", "disable", s.job())
			stop()
			restoreError = errors.Join(restoreError, preferenceError)
		}
		if restoreError != nil {
			return restoreError
		}
	}
	return removeIfPresent(s.backupPath())
}
