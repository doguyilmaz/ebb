package svc

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"os"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

var ErrReviewChanged = errors.New("the background setup changed; review it again before confirming")

func (s Service) Review(ctx context.Context, action string) (api.ServiceReview, error) {
	if !validServiceAction(action) {
		return api.ServiceReview{}, errors.New("invalid service action")
	}
	if s.Env.OS() != "darwin" {
		return blockedServiceReview(action, "unsupported", "Background service changes require macOS.", nil), nil
	}
	if sys.Sandboxed(s.Env) {
		return blockedServiceReview(action, "sample-workspace", "Service changes are unavailable in the sample workspace.", nil), nil
	}
	if temporary(s.Exe) {
		return blockedServiceReview(action, "temporary-app", "Keep ebb in a permanent location before changing its background service.", nil), nil
	}
	ctx, stop := context.WithTimeout(ctx, 8*time.Second)
	defer stop()
	return s.review(ctx, action, &localTransitionControl{s: s, skipConfiguration: action == "uninstall"})
}

func validServiceAction(action string) bool {
	return action == "install" || action == "restart" || action == "uninstall" || action == "recover"
}

func blockedServiceReview(action, reason, message string, err error) api.ServiceReview {
	review := api.ServiceReview{Action: action, Reason: reason, Message: message}
	if err != nil {
		review.Detail = err.Error()
	}
	return review
}

// review performs inspections only: no change journal, reservation, launchd
// mutation, or retained lease. Start revalidates the fingerprint under its lease.
func (s Service) review(ctx context.Context, action string, control transitionControl) (api.ServiceReview, error) {
	if !validServiceAction(action) {
		return api.ServiceReview{}, errors.New("invalid service action")
	}
	if err := ctx.Err(); err != nil {
		return api.ServiceReview{}, err
	}
	var candidate serviceCandidate
	var recovery *serviceBackup
	if action == "recover" {
		backup, err := s.recoveryBackup(ctx)
		if err != nil {
			return blockedServiceReview(action, "recovery-unavailable", "The previous setup could not be checked.", err), nil
		}
		recovery = &backup
		control.resume(backup)
		candidate = backup.Candidate
		if backup.Loaded {
			candidate, err = control.restoreCandidate(ctx, backup.PreviousExe)
			if err != nil {
				return blockedServiceReview(action, "recovery-unavailable", "The previous app must be available before restoring its service.", err), nil
			}
		}
	} else {
		if _, err := os.Lstat(s.backupPath()); err == nil {
			return blockedServiceReview(action, "recovery-required", "Restore the previous setup before making another service change.", nil), nil
		} else if !os.IsNotExist(err) {
			return api.ServiceReview{}, err
		}
		var err error
		candidate, err = control.candidate(ctx)
		if err != nil {
			return blockedServiceReview(action, "candidate-unavailable", "This app could not be verified for the service change.", err), nil
		}
	}
	target, err := control.inspect(ctx)
	if errors.Is(err, ErrLegacyChange) {
		review := blockedServiceReview(action, "older-service", "This background service comes from an older ebb that cannot hand over by itself. Let it finish ongoing tasks, run this command in Terminal, then check again. If you stop here, the older service starts again at the next login.", nil)
		review.Detail = "launchctl bootout " + s.job()
		review.CurrentVersion = s.recordedVersion()
		review.CandidateVersion = candidate.Version
		return review, nil
	}
	if err != nil {
		return blockedServiceReview(action, "service-unavailable", "The current background setup could not be verified.", err), nil
	}
	if target.Process.PID == os.Getpid() {
		return blockedServiceReview(action, "external-controller", "Open the current ebb app to review this change.", nil), nil
	}
	path, _ := s.Definition()
	var definition []byte
	var mode uint32
	existed := false
	if info, err := os.Lstat(path); err == nil {
		if !info.Mode().IsRegular() || info.Mode()&0o022 != 0 || info.Size() > 1<<20 {
			return blockedServiceReview(action, "definition-unavailable", "The saved background setup needs attention before it can be changed.", nil), nil
		}
		definition, err = os.ReadFile(path)
		if err != nil {
			return api.ServiceReview{}, err
		}
		mode = uint32(info.Mode().Perm())
		existed = true
	} else if !os.IsNotExist(err) {
		return api.ServiceReview{}, err
	}
	if action != "recover" && existed && target.Exe != "" {
		defined, err := s.definitionProgram(ctx, definition)
		if err != nil || !sameExecutable(defined, target.Exe) {
			return blockedServiceReview(action, "definition-unavailable", "The running service differs from the saved setup. Review it before continuing.", err), nil
		}
	}
	disabled, err := s.Env.Run(ctx, "", "launchctl", "print-disabled", s.domain())
	if err != nil {
		return blockedServiceReview(action, "login-preference-unavailable", "The background login preference could not be read.", err), nil
	}
	isDisabled := disabledLine.Match(disabled)
	if action == "restart" && isDisabled {
		return blockedServiceReview(action, "login-disabled", "Turn ebb on in Login Items before restarting its service.", nil), nil
	}
	token, err := serviceReviewFingerprint(action, candidate, target, definition, mode, existed, s.Wanted(), isDisabled, recovery)
	if err != nil {
		return api.ServiceReview{}, err
	}
	return api.ServiceReview{Action: action, Available: true, Message: "The setup was checked. It will be checked again when you confirm.", CurrentVersion: s.recordedVersion(), CandidateVersion: candidate.Version, Token: token}, nil
}

func (s Service) recordedVersion() string {
	var daemon api.Daemon
	if state.LoadJSON(statusPath(s.StateDir), &daemon) == nil && candidateVersion.MatchString(daemon.Version) {
		return daemon.Version
	}
	return ""
}

func serviceReviewFingerprint(action string, candidate serviceCandidate, target serviceTarget, definition []byte, mode uint32, existed, wanted, disabled bool, recovery *serviceBackup) (string, error) {
	data, err := json.Marshal(struct {
		Action                    string
		Candidate                 serviceCandidate
		Target                    serviceTarget
		Definition                []byte
		Mode                      uint32
		Existed, Wanted, Disabled bool
		Recovery                  *serviceBackup
	}{action, candidate, target, definition, mode, existed, wanted, disabled, recovery})
	if err != nil {
		return "", err
	}
	digest := sha256.Sum256(data)
	return hex.EncodeToString(digest[:]), nil
}

func (s Service) matchReview(action string, candidate serviceCandidate, target serviceTarget, definition []byte, mode uint32, existed, wanted, disabled bool, recovery *serviceBackup) error {
	if s.ReviewToken == "" {
		return nil
	}
	token, err := serviceReviewFingerprint(action, candidate, target, definition, mode, existed, wanted, disabled, recovery)
	if err != nil {
		return err
	}
	if token != s.ReviewToken {
		return ErrReviewChanged
	}
	return nil
}
