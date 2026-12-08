package svc

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/plist"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

type serviceRecord struct {
	PID      int    `json:"pid"`
	Port     int    `json:"port"`
	Version  string `json:"version"`
	Daemon   bool   `json:"daemon"`
	Instance string `json:"instance"`
}

type launchJob struct {
	Label     string   `json:"Label"`
	PID       int      `json:"PID"`
	Program   string   `json:"Program"`
	Arguments []string `json:"ProgramArguments"`
}

func (job *launchJob) UnmarshalJSON(data []byte) error {
	var raw struct {
		Label     string          `json:"Label"`
		PID       json.RawMessage `json:"PID"`
		Program   string          `json:"Program"`
		Arguments []string        `json:"ProgramArguments"`
	}
	if err := json.Unmarshal(data, &raw); err != nil {
		return err
	}
	pid := 0
	if len(raw.PID) != 0 && string(raw.PID) != "null" {
		if err := json.Unmarshal(raw.PID, &pid); err != nil {
			var value string
			if json.Unmarshal(raw.PID, &value) != nil {
				return errors.New("invalid loaded service PID")
			}
			pid, err = strconv.Atoi(value)
			if err != nil {
				return errors.New("invalid loaded service PID")
			}
		}
	}
	*job = launchJob{Label: raw.Label, PID: pid, Program: raw.Program, Arguments: raw.Arguments}
	return nil
}

type localTransitionControl struct {
	s                 Service
	verified          serviceCandidate
	previousExe       string
	allowStarting     bool
	skipConfiguration bool
}

func sameExecutable(a, b string) bool {
	x, err := filepath.EvalSymlinks(a)
	if err != nil {
		return false
	}
	y, err := filepath.EvalSymlinks(b)
	return err == nil && filepath.Clean(x) == filepath.Clean(y)
}

// runsProgram also accepts a program replaced on disk after the service
// started, as copying a new app over the old one does, when the service's own
// record names that program for this process.
func runsProgram(process sys.ProcessIdentity, program string, daemon api.Daemon) bool {
	return sameExecutable(process.Executable, program) ||
		daemon.PID == process.PID && program != "" && filepath.Clean(daemon.Exe) == filepath.Clean(program)
}

var candidateVersion = regexp.MustCompile(`^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$`)

func (c *localTransitionControl) candidate(ctx context.Context) (serviceCandidate, error) {
	if temporary(c.s.Exe) {
		return serviceCandidate{}, errTemporary
	}
	verified := serviceCandidate{Exe: c.s.Exe}
	digest, err := fileDigest(c.s.Exe)
	if err != nil {
		return verified, err
	}
	if bundle := sys.AppBundlePath(c.s.Exe); bundle != "" {
		if _, err := c.s.Env.Run(ctx, "", "/usr/bin/codesign", "--verify", "--strict", "--deep", bundle); err != nil {
			return verified, errors.New("candidate app signature could not be verified")
		}
	}
	query, stop := context.WithTimeout(ctx, 5*time.Second)
	defer stop()
	data, err := c.s.Env.Run(query, "", c.s.Exe, "daemon", "candidate", "--json")
	if err != nil {
		return verified, errors.New("candidate does not support verified background-service changes")
	}
	if err := json.Unmarshal(data, &verified.ServiceCandidate); err != nil || !candidateVersion.MatchString(verified.Version) || verified.OS != "darwin" || !slices.Contains(verified.Capabilities, state.ServiceTransitionCapability) {
		return verified, errors.New("candidate background-service metadata is incompatible")
	}
	verified.Digest = digest
	if !c.skipConfiguration {
		if _, err := c.s.Env.Run(query, "", c.s.Exe, "daemon", "validate-service"); err != nil {
			return verified, errors.New("candidate configuration or rules need attention before changing the service")
		}
	}
	c.verified = verified
	return verified, nil
}

func (c *localTransitionControl) restoreCandidate(ctx context.Context, path string) (serviceCandidate, error) {
	previous := c.s
	previous.Exe = path
	return (&localTransitionControl{s: previous, skipConfiguration: c.skipConfiguration}).candidate(ctx)
}

func (c *localTransitionControl) resume(backup serviceBackup) {
	c.verified, c.previousExe = backup.Candidate, backup.PreviousExe
}

func (s Service) definitionProgram(ctx context.Context, data []byte) (string, error) {
	if value := program(data); value != "" {
		return value, nil
	}
	encoded, err := plist.JSON(ctx, s.Env, data)
	if err != nil {
		return "", err
	}
	var definition launchJob
	if err := json.Unmarshal(encoded, &definition); err != nil || definition.Label != Label {
		return "", errors.New("saved service definition could not be decoded")
	}
	if definition.Program == "" && len(definition.Arguments) > 0 {
		definition.Program = definition.Arguments[0]
	}
	return definition.Program, nil
}

func (c *localTransitionControl) job(ctx context.Context) (launchJob, bool, error) {
	data, err := c.s.Env.Run(ctx, "", "launchctl", "list", Label)
	if err != nil {
		var exited interface {
			error
			ExitCode() int
		}
		if errors.As(err, &exited) && (exited.ExitCode() == 113 || exited.ExitCode() == 3) {
			return launchJob{}, false, nil
		}
		return launchJob{}, false, fmt.Errorf("read loaded service: %w", err)
	}
	listing, ok := sys.ParseLaunchAgentListing(string(data))
	if !ok {
		return launchJob{}, false, errors.New("loaded service description could not be decoded")
	}
	job := launchJob{Label: listing.Label, PID: listing.PID, Program: listing.Program, Arguments: listing.Arguments}
	if job.Label != Label {
		return job, false, errors.New("loaded service identity could not be verified")
	}
	if job.Program == "" && len(job.Arguments) != 0 {
		job.Program = job.Arguments[0]
	}
	if !filepath.IsAbs(job.Program) || job.PID < 0 {
		return job, false, errors.New("loaded service program could not be verified")
	}
	return job, true, nil
}

func (c *localTransitionControl) inspect(ctx context.Context) (serviceTarget, error) {
	job, loaded, err := c.job(ctx)
	if err != nil {
		return serviceTarget{}, err
	}
	target := serviceTarget{Loaded: loaded}
	target.Exe = job.Program
	var daemon api.Daemon
	_ = state.LoadJSON(statusPath(c.s.StateDir), &daemon)
	if !loaded {
		if process, present := sys.ProcessAt(daemon.PID); present && sameExecutable(process.Executable, daemon.Exe) {
			return target, errors.New("the current daemon is outside this launchd service")
		}
		return target, nil
	}
	if job.PID == 0 {
		if !slices.Contains(daemon.Capabilities, state.ServiceTransitionCapability) || !sameExecutable(job.Program, daemon.Exe) {
			return target, ErrLegacyChange
		}
		return target, nil
	}
	process, present := sys.ProcessAt(job.PID)
	if !present {
		return target, errors.New("the loaded service changed during inspection; retry")
	}
	if process.UID != uint32(c.s.UID) || !runsProgram(process, job.Program, daemon) {
		// Copying an app over an older one moves the running service's program
		// away; an older service still has to be stopped by hand.
		if process.UID == uint32(c.s.UID) && !c.allowStarting && !slices.Contains(daemon.Capabilities, state.ServiceTransitionCapability) {
			return target, ErrLegacyChange
		}
		return target, errors.New("the loaded service process does not match its program")
	}
	target.Process = process
	if c.allowStarting && sameExecutable(job.Program, c.verified.Exe) {
		if digest, err := fileDigest(c.verified.Exe); err != nil || digest != c.verified.Digest {
			return target, errors.New("replacement executable changed during recovery")
		}
	} else if daemon.PID != job.PID || !runsProgram(process, daemon.Exe, daemon) || !slices.Contains(daemon.Capabilities, state.ServiceTransitionCapability) {
		return target, ErrLegacyChange
	}
	var record serviceRecord
	_ = state.LoadJSON(filepath.Join(c.s.StateDir, "server.json"), &record)
	if record.PID == job.PID && record.Daemon && record.Instance != "" && record.Port > 0 && record.Port <= 65535 {
		target.Record, target.Serving = record, true
	} else if !daemon.Waiting && !c.allowStarting {
		return target, errors.New("the daemon is not ready for a verified change; retry")
	}
	if !c.allowStarting {
		c.previousExe = process.Executable
	}
	return target, nil
}

func (c *localTransitionControl) rpc(ctx context.Context, target serviceTarget, method, path string, body, out any) error {
	current, present := sys.ProcessAt(target.Process.PID)
	var record serviceRecord
	if !present || current != target.Process || state.LoadJSON(filepath.Join(c.s.StateDir, "server.json"), &record) != nil || record != target.Record {
		return errors.New("the serving engine changed during handoff")
	}
	token, err := os.ReadFile(filepath.Join(c.s.StateDir, "ui-token"))
	if err != nil || len(strings.TrimSpace(string(token))) < 32 {
		return errors.New("local service authentication is unavailable")
	}
	var encoded []byte
	if body != nil {
		encoded, err = json.Marshal(body)
		if err != nil {
			return err
		}
	}
	request, err := http.NewRequestWithContext(ctx, method, fmt.Sprintf("http://127.0.0.1:%d/api/v1%s", record.Port, path), bytes.NewReader(encoded))
	if err != nil {
		return err
	}
	request.Header.Set("Authorization", "Bearer "+strings.TrimSpace(string(token)))
	request.Header.Set("Content-Type", "application/json")
	transport := &http.Transport{Proxy: nil, DialContext: (&net.Dialer{Timeout: time.Second}).DialContext}
	defer transport.CloseIdleConnections()
	client := &http.Client{Timeout: 3 * time.Second, Transport: transport, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	response, err := client.Do(request)
	if err != nil {
		return errors.New("the serving engine did not answer the change request")
	}
	defer response.Body.Close()
	if response.StatusCode >= 300 {
		var failure struct {
			Error string `json:"error"`
		}
		_ = json.NewDecoder(io.LimitReader(response.Body, 8192)).Decode(&failure)
		if failure.Error != "" {
			return errors.New(failure.Error)
		}
		return fmt.Errorf("engine change request returned %d", response.StatusCode)
	}
	if out != nil {
		return json.NewDecoder(io.LimitReader(response.Body, 1<<20)).Decode(out)
	}
	return nil
}

func (c *localTransitionControl) prepare(ctx context.Context, target serviceTarget) (string, error) {
	if !target.Serving {
		return "", nil
	}
	var health api.Health
	if err := c.rpc(ctx, target, "GET", "/health", nil, &health); err != nil {
		return "", err
	}
	if !health.OK || health.Port != target.Record.Port || !slices.Contains(health.Capabilities, state.ServiceTransitionCapability) || !slices.Contains(health.Capabilities, "idle-engine-handoff-v1") {
		return "", ErrLegacyChange
	}
	var reservation struct {
		Ticket string `json:"ticket"`
	}
	if err := c.rpc(ctx, target, "POST", "/engine/handoff/prepare", struct{}{}, &reservation); err != nil {
		return "", err
	}
	if reservation.Ticket == "" {
		return "", errors.New("engine did not reserve its handoff")
	}
	return reservation.Ticket, nil
}

func (c *localTransitionControl) abort(ctx context.Context, target serviceTarget, ticket string) error {
	if ticket == "" {
		return nil
	}
	return c.rpc(ctx, target, "POST", "/engine/handoff/abort", map[string]string{"ticket": ticket}, nil)
}

func (c *localTransitionControl) commit(ctx context.Context, target serviceTarget, ticket string) error {
	if ticket == "" {
		return nil
	}
	return c.rpc(ctx, target, "POST", "/engine/handoff/commit", map[string]string{"ticket": ticket}, nil)
}

func (c *localTransitionControl) stopped(ctx context.Context, target serviceTarget) error {
	for {
		_, loaded, err := c.job(ctx)
		if err != nil {
			return err
		}
		current, alive := sys.ProcessAt(target.Process.PID)
		gone := !alive || current != target.Process
		if !loaded && (target.Process.PID == 0 || gone) {
			lease, err := state.TryLease(filepath.Join(c.s.StateDir, "daemon.lock"))
			if err == nil {
				lease.Close()
				return nil
			}
			if !errors.Is(err, state.ErrLeaseBusy) {
				return err
			}
		}
		select {
		case <-ctx.Done():
			return errors.New("previous service did not finish shutdown")
		case <-time.After(50 * time.Millisecond):
		}
	}
}

func (c *localTransitionControl) verify(ctx context.Context, expected serviceCandidate) error {
	for {
		job, loaded, err := c.job(ctx)
		if err != nil {
			return err
		}
		if loaded && job.PID > 0 {
			process, present := sys.ProcessAt(job.PID)
			var daemon api.Daemon
			_ = state.LoadJSON(statusPath(c.s.StateDir), &daemon)
			if present && process.UID == uint32(c.s.UID) && sameExecutable(process.Executable, expected.Exe) && daemon.PID == job.PID && sameExecutable(daemon.Exe, expected.Exe) && slices.Contains(daemon.Capabilities, state.ServiceTransitionCapability) && (expected.Version == "" || daemon.Version == expected.Version) {
				if expected.Digest != "" {
					digest, err := fileDigest(expected.Exe)
					if err != nil || digest != expected.Digest {
						return errors.New("verified service executable changed")
					}
				}
				if daemon.Waiting {
					return nil
				}
				var record serviceRecord
				if state.LoadJSON(filepath.Join(c.s.StateDir, "server.json"), &record) == nil && record.PID == job.PID && record.Daemon && record.Instance != "" {
					target := serviceTarget{Loaded: true, Process: process, Serving: true, Record: record}
					var health api.Health
					if err := c.rpc(ctx, target, "GET", "/health", nil, &health); err == nil && health.OK && health.Port == record.Port && slices.Contains(health.Capabilities, state.ServiceTransitionCapability) && (expected.Version == "" || health.Version == expected.Version) {
						return nil
					}
				}
			}
		}
		if loaded && job.PID == 0 && expected.MayBeInactive && sameExecutable(job.Program, expected.Exe) {
			return nil
		}
		select {
		case <-ctx.Done():
			return errors.New("replacement service could not be verified")
		case <-time.After(50 * time.Millisecond):
		}
	}
}

func (c *localTransitionControl) safeToUnload(ctx context.Context, candidate serviceCandidate) error {
	c.allowStarting = true
	job, loaded, err := c.job(ctx)
	if err != nil || !loaded {
		return err
	}
	if !sameExecutable(job.Program, candidate.Exe) && (c.previousExe == "" || !sameExecutable(job.Program, c.previousExe)) {
		return errors.New("a different service took over; automatic recovery stopped")
	}
	if job.PID > 0 {
		process, present := sys.ProcessAt(job.PID)
		if present && (process.UID != uint32(c.s.UID) || !sameExecutable(process.Executable, job.Program)) {
			return errors.New("recovery process identity does not match")
		}
	}
	return nil
}
