package sys

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"time"
)

type LaunchAgentState string

const (
	LaunchAgentUnknown       LaunchAgentState = "unverified"
	LaunchAgentRegistered    LaunchAgentState = "registered"
	LaunchAgentNotRegistered LaunchAgentState = "not-registered"
)

func LaunchAgentRegistration(ctx context.Context, env Env, label string) LaunchAgentState {
	if env.OS() != "darwin" || ctx.Err() != nil || !validLaunchAgentLabel(label) {
		return LaunchAgentUnknown
	}
	reader, ok := env.(interface {
		launchAgentRegistration(context.Context, string) LaunchAgentState
	})
	if !ok {
		return LaunchAgentUnknown
	}
	state := reader.launchAgentRegistration(ctx, label)
	if ctx.Err() != nil || (state != LaunchAgentRegistered && state != LaunchAgentNotRegistered) {
		return LaunchAgentUnknown
	}
	return state
}

func validLaunchAgentLabel(label string) bool {
	return len(label) > 0 && len(label) <= 255 && launchAgentAlphaNumeric(rune(label[0])) &&
		!strings.ContainsFunc(label, func(r rune) bool {
			return !launchAgentAlphaNumeric(r) && !strings.ContainsRune(".-_", r)
		})
}

func launchAgentAlphaNumeric(r rune) bool {
	return r >= 'a' && r <= 'z' || r >= 'A' && r <= 'Z' || r >= '0' && r <= '9'
}

func (r real) launchAgentRegistration(ctx context.Context, label string) LaunchAgentState {
	if Sandboxed(r) || r.Getenv(HomeEnv) != "" || os.Getuid() == 0 || os.Getuid() != os.Geteuid() {
		return LaunchAgentUnknown
	}
	return readLaunchAgentRegistration(ctx, os.Getuid(), label, readLaunchctl)
}

func (o overlay) launchAgentRegistration(ctx context.Context, label string) LaunchAgentState {
	if Sandboxed(o) || o.Getenv(HomeEnv) != "" {
		return LaunchAgentUnknown
	}
	return LaunchAgentRegistration(ctx, o.Env, label)
}

func (f *Fake) launchAgentRegistration(ctx context.Context, label string) LaunchAgentState {
	if f.LaunchAgentRegistrationFn == nil {
		return LaunchAgentUnknown
	}
	return f.LaunchAgentRegistrationFn(ctx, label)
}

type launchctlResult struct {
	stdout, stderr string
	status         int
}

type launchctlRunner func(context.Context, ...string) (launchctlResult, error)

func readLaunchAgentRegistration(ctx context.Context, uid int, label string,
	run launchctlRunner) LaunchAgentState {
	ctx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()
	account := strconv.Itoa(uid)
	if !launchctlSessionMatches(ctx, run, "manageruid", account) || !launchctlSessionMatches(ctx, run, "managername", "Aqua") {
		return LaunchAgentUnknown
	}
	for _, request := range launchAgentLookups(account, label) {
		result, err := run(ctx, request.args...)
		if err != nil || ctx.Err() != nil {
			return LaunchAgentUnknown
		}
		if result.status == 0 {
			return LaunchAgentRegistered
		}
		// Diagnostic formats differ across macOS versions. Only the complete
		// response for this exact domain and label can establish absence.
		if !request.isAbsent(result) {
			return LaunchAgentUnknown
		}
	}
	if !launchctlSessionMatches(ctx, run, "managername", "Aqua") || !launchctlSessionMatches(ctx, run, "manageruid", account) || ctx.Err() != nil {
		return LaunchAgentUnknown
	}
	return LaunchAgentNotRegistered
}

func launchctlSessionMatches(ctx context.Context, run launchctlRunner, command, expected string) bool {
	result, err := run(ctx, command)
	return err == nil && ctx.Err() == nil && result.status == 0 && result.stderr == "" && result.stdout == expected+"\n"
}

type launchAgentLookup struct {
	args    []string
	missing string
}

func (request launchAgentLookup) isAbsent(result launchctlResult) bool {
	return result.status == 113 && result.stdout == "" && result.stderr == request.missing
}

func launchAgentLookups(account, label string) [4]launchAgentLookup {
	prefix := "Could not find service " + strconv.Quote(label) + " in domain for "
	return [4]launchAgentLookup{
		{[]string{"list", label}, prefix + "port\n"},
		{[]string{"print", "gui/" + account + "/" + label}, "Bad request.\n" + prefix + "user gui: " + account + "\n"},
		{[]string{"print", "user/" + account + "/" + label}, "Bad request.\n" + prefix + "uid: " + account + "\n"},
		{[]string{"print", "system/" + label}, "Bad request.\n" + prefix + "system\n"},
	}
}

type launchctlOutput struct {
	buffer   bytes.Buffer
	overflow bool
}

func (out *launchctlOutput) Write(data []byte) (int, error) {
	if len(data) > 64<<10-out.buffer.Len() {
		out.overflow = true
		return 0, errors.New("launchctl output exceeded its bound")
	}
	return out.buffer.Write(data)
}

func readLaunchctl(ctx context.Context, args ...string) (launchctlResult, error) {
	cmd := exec.CommandContext(ctx, "/bin/launchctl", args...)
	cmd.Env = []string{"PATH=/usr/bin:/bin", "LANG=C", "LC_ALL=C"}
	cmd.WaitDelay = 200 * time.Millisecond
	var stdout, stderr launchctlOutput
	cmd.Stdout, cmd.Stderr = &stdout, &stderr
	err := cmd.Run()
	if stdout.overflow || stderr.overflow {
		return launchctlResult{}, errors.New("launchctl output exceeded its bound")
	}
	result := launchctlResult{stdout: stdout.buffer.String(), stderr: stderr.buffer.String()}
	if err == nil {
		return result, nil
	}
	var exit *exec.ExitError
	if errors.As(err, &exit) && ctx.Err() == nil {
		result.status = exit.ExitCode()
		return result, nil
	}
	return launchctlResult{}, fmt.Errorf("launchctl unavailable: %w", err)
}
