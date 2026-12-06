package sys

import (
	"context"
	"crypto/sha256"
	"errors"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
	"unicode"
)

// LaunchAgentInvocation is the verified program and the digest of its
// ProgramArguments, joined with NUL separators. Zero means no array.
type LaunchAgentInvocation struct {
	Program   string
	Arguments [sha256.Size]byte
}

// PrepareLaunchAgentTrash requires either confirmed absence or the exact
// per-user Aqua registration from this configuration. Recheck pins the
// reviewed app, file and label just before a possible service stop.
// The result indicates whether launchd could already have changed.
func PrepareLaunchAgentTrash(ctx context.Context, env Env, label, path string, invocation LaunchAgentInvocation, recheck func(context.Context) error) (bool, error) {
	unverified := errors.New("the current service registration could not be verified")
	if env.OS() != "darwin" || !validLaunchAgentLabel(label) ||
		!launchctlAbsolutePath(path) || !launchctlAbsolutePath(invocation.Program) {
		return false, unverified
	}
	var run launchctlRunner
	switch e := env.(type) {
	case *Fake:
		if e.LaunchctlFn != nil {
			run = func(ctx context.Context, args ...string) (launchctlResult, error) {
				out, stderr, status, err := e.LaunchctlFn(ctx, args...)
				return launchctlResult{stdout: out, stderr: stderr, status: status}, err
			}
		}
	case overlay:
		if !Sandboxed(env) && env.Getenv(HomeEnv) == "" {
			return PrepareLaunchAgentTrash(ctx, e.Env, label, path, invocation, recheck)
		}
	case real:
		if !Sandboxed(env) && env.Getenv(HomeEnv) == "" && os.Getuid() != 0 && os.Getuid() == os.Geteuid() {
			run = readLaunchctl
		}
	}
	if run == nil {
		if Isolated(env) {
			// The sandbox uses an owned home and cannot change host jobs.
			return false, recheck(ctx)
		}
		return false, unverified
	}
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	uid := os.Getuid()
	state := readLaunchAgentRegistration(ctx, uid, label, run)
	if state == LaunchAgentUnknown {
		return false, unverified
	}
	if err := recheck(ctx); err != nil {
		return false, err
	}
	if state == LaunchAgentNotRegistered {
		// Check the file and definitions before the final absence read.
		if readLaunchAgentRegistration(ctx, uid, label, run) != LaunchAgentNotRegistered {
			return false, unverified
		}
		return false, nil
	}
	account := strconv.Itoa(uid)
	lookups := launchAgentLookups(account, label)
	for _, request := range lookups[2:] {
		result, err := run(ctx, request.args...)
		if err != nil || !request.isAbsent(result) {
			return false, errors.New("the service could not be limited to the current GUI session")
		}
	}
	if !launchctlSessionMatches(ctx, run, "manageruid", account) || !launchctlSessionMatches(ctx, run, "managername", "Aqua") {
		return false, unverified
	}
	listing, err := run(ctx, lookups[0].args...)
	if err != nil || listing.status != 0 || listing.stderr != "" || !matchesLaunchAgentInvocation(listing.stdout, label, invocation) {
		return false, errors.New("the registered service did not match the reviewed program invocation")
	}
	request := lookups[1]
	service, err := run(ctx, request.args...)
	if err != nil || ctx.Err() != nil || service.status != 0 || service.stderr != "" ||
		!matchesLaunchAgentRegistration(service.stdout, request.args[1], path, invocation.Program) {
		return false, errors.New("the registered service did not match the reviewed configuration and program")
	}
	// Use the already verified service target. A new plist at the same path
	// cannot redirect this command to a different label.
	result, err := run(ctx, "bootout", request.args[1])
	if err != nil || result.status != 0 || result.stdout != "" || result.stderr != "" || ctx.Err() != nil {
		return true, errors.New("macOS did not confirm the service stop")
	}
	if readLaunchAgentRegistration(ctx, uid, label, run) != LaunchAgentNotRegistered {
		return true, errors.New("macOS did not confirm that the service registration was removed")
	}
	return true, nil
}

func launchctlAbsolutePath(path string) bool {
	return len(path) <= 4096 && filepath.IsAbs(path) && filepath.Clean(path) == path && !strings.ContainsFunc(path, unicode.IsControl)
}

// launchctl print has no stable machine-readable format. Accept only the
// known header and field order, and fail closed on unfamiliar output.
func matchesLaunchAgentRegistration(output, service, path, program string) bool {
	lines := strings.Split(output, "\n")
	if len(lines) < 8 || lines[0] != service+" = {" || lines[len(lines)-2] != "}" || lines[len(lines)-1] != "" ||
		lines[2] != "\tpath = "+path || lines[3] != "\ttype = LaunchAgent" {
		return false
	}
	count, ok := strings.CutPrefix(lines[1], "\tactive count = ")
	if _, err := strconv.ParseUint(count, 10, 32); !ok || err != nil {
		return false
	}
	state, ok := strings.CutPrefix(lines[4], "\tstate = ")
	if !ok || state == "" || strings.ContainsFunc(state, unicode.IsControl) {
		return false
	}
	fields := lines[5:]
	if bundleID, ok := strings.CutPrefix(fields[0], "\tbundle id = "); ok {
		if !validLaunchAgentLabel(bundleID) {
			return false
		}
		fields = fields[1:]
	}
	if fields[0] == "" {
		fields = fields[1:]
	}
	if fields[0] != "\tprogram = "+program {
		return false
	}
	for _, line := range fields[1:] {
		if strings.HasPrefix(line, "\tpath = ") || strings.HasPrefix(line, "\ttype = ") ||
			strings.HasPrefix(line, "\tprogram = ") {
			return false
		}
	}
	return true
}

// The current session's quoted job listing provides the invocation without
// relying on the unquoted arguments in the scoped print diagnostics.
func matchesLaunchAgentInvocation(output, label string, invocation LaunchAgentInvocation) bool {
	body, ok := strings.CutPrefix(output, "{\n")
	if !ok || !strings.HasSuffix(body, "};\n") {
		return false
	}
	var foundLabel, foundProgram, foundArguments bool
	inArguments := false
	var args []string
	for _, line := range strings.Split(body, "\n") {
		switch {
		case inArguments:
			if line == "\t);" {
				inArguments = false
				continue
			}
			quoted, ok := strings.CutPrefix(line, "\t\t")
			if !ok || !strings.HasPrefix(quoted, "\"") || !strings.HasSuffix(quoted, "\";") {
				return false
			}
			value, err := strconv.Unquote(strings.TrimSuffix(quoted, ";"))
			if err != nil || strings.ContainsFunc(value, unicode.IsControl) {
				return false
			}
			args = append(args, value)
		case strings.HasPrefix(line, "\t\"Label\""):
			if foundLabel || line != "\t\"Label\" = "+strconv.Quote(label)+";" {
				return false
			}
			foundLabel = true
		case strings.HasPrefix(line, "\t\"Program\""):
			if foundProgram || line != "\t\"Program\" = "+strconv.Quote(invocation.Program)+";" {
				return false
			}
			foundProgram = true
		case strings.HasPrefix(line, "\t\"ProgramArguments\""):
			if foundArguments || line != "\t\"ProgramArguments\" = (" {
				return false
			}
			foundArguments, inArguments = true, true
		}
	}
	if !foundLabel || !foundProgram || inArguments {
		return false
	}
	if !foundArguments {
		return invocation.Arguments == ([sha256.Size]byte{})
	}
	return len(args) > 0 && sha256.Sum256([]byte(strings.Join(args, "\x00"))) == invocation.Arguments
}
