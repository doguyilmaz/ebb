package svc

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"

	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

var ErrPaused = errors.New("the background service is paused; resume with ebb daemon start")

func (s Service) pausePath() string { return filepath.Join(s.StateDir, "service-paused") }

func (s Service) Paused() bool {
	_, err := os.Lstat(s.pausePath())
	return !os.IsNotExist(err)
}

// A login launch has no controller. During an explicit change only the
// controller can clear a pause, after verifying the new process.
func (s Service) OnDaemonLaunch() error {
	if !s.Paused() {
		return nil
	}
	lease, err := state.TrySharedLease(filepath.Join(s.StateDir, state.ServiceTransitionLock))
	if errors.Is(err, state.ErrLeaseBusy) {
		return nil
	}
	if err != nil {
		return err
	}
	defer lease.Close()
	return removeIfPresent(s.pausePath())
}

func (s Service) Start(ctx context.Context) (string, error) {
	if sys.Sandboxed(s.Env) {
		return "", sys.ErrSandbox
	}
	return s.transition(ctx, "start", &localTransitionControl{s: s})
}

func (s Service) Stop(ctx context.Context) (string, error) {
	if sys.Sandboxed(s.Env) {
		return "", sys.ErrSandbox
	}
	return s.transition(ctx, "stop", &localTransitionControl{s: s, skipConfiguration: true})
}

func (s Service) startInstalled(ctx context.Context, control transitionControl, backup serviceBackup, definition string) error {
	if backup.Disabled {
		return errors.New("the background service is turned off in Login Items")
	}
	if !backup.Loaded {
		if !bytes.Equal(backup.Definition, []byte(definition)) {
			return errors.New("the installed service differs from this copy of ebb; use ebb daemon restart to update it")
		}
		path, _ := s.Definition()
		if _, err := s.Env.Run(ctx, "", "launchctl", "bootstrap", s.domain(), path); err != nil {
			return fmt.Errorf("start installed service: %w", err)
		}
		if err := control.verify(ctx, backup.Candidate); err != nil {
			return err
		}
	} else if !backup.Active {
		return errors.New("the service is loaded but is not running; try ebb daemon restart")
	}
	return removeIfPresent(s.pausePath())
}

func (s Service) stopInstalled(ctx context.Context, control transitionControl, target serviceTarget, ticket string) error {
	paused := s.Paused()
	if !paused {
		if err := state.WriteAtomic(s.pausePath(), nil, 0o600); err != nil {
			return err
		}
	}
	if !target.Loaded {
		return nil
	}
	err := control.commit(ctx, target, ticket)
	if err == nil {
		err = s.unload(ctx, control, target)
	}
	if err != nil && !paused {
		err = errors.Join(err, removeIfPresent(s.pausePath()))
	}
	return err
}

func (s Service) unload(ctx context.Context, control transitionControl, target serviceTarget) error {
	if target.Loaded {
		if _, err := s.Env.Run(ctx, "", "launchctl", "bootout", s.job()); err != nil {
			if current, checkError := control.inspect(ctx); checkError != nil || current.Loaded {
				return fmt.Errorf("unload previous service: %w", err)
			}
		}
	}
	return control.stopped(ctx, target)
}
