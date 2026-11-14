package svc

import (
	"encoding/hex"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

// StartChange runs the fixed current helper outside the service process.
// It transfers the already-held transition lock through an inherited file
// description, so launchd cannot create a gap that admits destructive work.
func (s Service) StartChange(action string) (api.ServiceChange, error) {
	if action != "install" && action != "restart" && action != "uninstall" && action != "recover" {
		return api.ServiceChange{}, errors.New("invalid service action")
	}
	if s.ReviewToken != "" {
		decoded, err := hex.DecodeString(s.ReviewToken)
		if err != nil || len(decoded) != 32 {
			return api.ServiceChange{}, ErrReviewChanged
		}
	}
	if s.Env.OS() != "darwin" {
		return api.ServiceChange{}, ErrUnsupported
	}
	if sys.Sandboxed(s.Env) {
		return api.ServiceChange{}, sys.ErrSandbox
	}
	if temporary(s.Exe) {
		return api.ServiceChange{}, errTemporary
	}
	lease, err := s.claimTransition()
	if err != nil {
		return api.ServiceChange{}, err
	}
	defer lease.Close()
	childFile, err := lease.ChildFile()
	if err != nil {
		return api.ServiceChange{}, err
	}
	defer childFile.Close()
	if previous := s.ChangeStatus(); previous != nil && filepath.Dir(previous.Log) == filepath.Clean(s.StateDir) && filepath.Base(previous.Log) != "." {
		if info, err := os.Lstat(previous.Log); err == nil && info.Mode().IsRegular() && len(filepath.Base(previous.Log)) > len("service-change-") && filepath.Base(previous.Log)[:len("service-change-")] == "service-change-" {
			_ = os.Remove(previous.Log)
		}
	}
	log, err := os.CreateTemp(s.StateDir, "service-change-*.log")
	if err != nil {
		return api.ServiceChange{}, err
	}
	defer log.Close()
	change := api.ServiceChange{ID: state.NewToken(), Action: action, Phase: "queued", Started: time.Now(), Log: log.Name()}
	if err := state.SaveJSON(s.changePath(), change); err != nil {
		_ = os.Remove(log.Name())
		return change, err
	}
	command := exec.Command(s.Exe, "daemon", action, "--change-id", change.ID, "--transition-fd", "3")
	if s.ReviewToken != "" {
		command.Args = append(command.Args, "--expected-review", s.ReviewToken)
	}
	command.ExtraFiles = []*os.File{childFile}
	command.Env = []string{"HOME=" + s.Env.Home(), "TMPDIR=" + os.TempDir(), "PATH=/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"}
	for _, key := range []string{sys.HomeEnv, sys.SandboxEnv, "XDG_STATE_HOME", "XDG_CONFIG_HOME"} {
		if value := s.Env.Getenv(key); value != "" {
			command.Env = append(command.Env, key+"="+value)
		}
	}
	command.Stdout, command.Stderr = log, log
	if err := detachController(command); err != nil {
		change.Phase, change.Error = "failed", err.Error()
		_ = state.SaveJSON(s.changePath(), change)
		return change, err
	}
	if err := command.Start(); err != nil {
		change.Phase, change.Error = "failed", err.Error()
		_ = state.SaveJSON(s.changePath(), change)
		return change, err
	}
	go func() { _ = command.Wait() }()
	return change, nil
}
