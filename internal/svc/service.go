// Package svc installs ebb's background service as a launchd agent: it keeps
// the server and the change watcher running after the window is closed.
package svc

import (
	"context"
	"errors"
	"fmt"
	"html"
	"os"
	"path/filepath"
	"regexp"
	"strings"

	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

const Label = "com.doguyilmaz.ebb"

var ErrUnsupported = errors.New("the background service is for macOS")

type Service struct {
	Env          sys.Env
	StateDir     string
	Exe          string
	UID          int
	ChangeID     string
	TransitionFD int
	ReviewToken  string
	Automatic    bool
}

// Local describes the service for the running binary.
func Local(env sys.Env) Service {
	return Service{Env: env, StateDir: sys.StateDir(env), Exe: sys.Executable(env), UID: os.Getuid()}
}

// temporary: go run, go test and anything in a temp folder disappear.
func temporary(exe string) bool {
	if strings.Contains(exe, "/go-build") {
		return true
	}
	tmps := []string{os.TempDir(), "/tmp", "/private/tmp", "/var/folders", "/private/var/folders"}
	if r, err := filepath.EvalSymlinks(os.TempDir()); err == nil {
		tmps = append(tmps, r)
	}
	for _, t := range tmps {
		if t = strings.TrimSuffix(t, "/"); strings.HasPrefix(exe, t+"/") {
			return true
		}
	}
	return false
}

var errTemporary = errors.New("this ebb is a temporary build: install it first (brew install doguyilmaz/tap/ebb), then set up the service")

func LogPath(stateDir string) string { return filepath.Join(stateDir, "daemon.log") }

// wantedPath marks that the person turned the service on. Homebrew removes the
// service on every upgrade as well as on uninstall, so this is how the new
// version tells which one it was.
func wantedPath(stateDir string) string { return filepath.Join(stateDir, "service-wanted") }

// Definition is the launchd plist and where it goes. Run from ebb.app, it names
// the app, so Login Items shows ebb instead of whoever signed it.
func (s Service) Definition() (path, content string) {
	home := s.Env.Home()
	log := LogPath(s.StateDir)
	app := ""
	environment := ""
	for _, key := range []string{sys.HomeEnv, sys.SandboxEnv, "XDG_STATE_HOME", "XDG_CONFIG_HOME"} {
		if value := s.Env.Getenv(key); value != "" {
			environment += "\n    <key>" + key + "</key><string>" + xmlEscape(value) + "</string>"
		}
	}
	if id := s.bundleIdentifier(); id != "" {
		app = "\n  <key>AssociatedBundleIdentifiers</key><array><string>" + xmlEscape(id) + "</string></array>"
	}
	return filepath.Join(home, "Library", "LaunchAgents", Label+".plist"), fmt.Sprintf(`<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>%s</string>%s
  <key>ProgramArguments</key>
  <array>
    <string>%s</string>
    <string>daemon</string>
    <string>run</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:%s/.bun/bin:%s/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>%s
  </dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>%s</string>
  <key>StandardErrorPath</key><string>%s</string>
</dict>
</plist>
`, Label, app, xmlEscape(s.Exe), xmlEscape(home), xmlEscape(home), environment, xmlEscape(log), xmlEscape(log))
}

func xmlEscape(v string) string {
	return strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;", `"`, "&quot;").Replace(v)
}

func (s Service) run(ctx context.Context, args ...string) (string, error) {
	note := strings.Join(args, " ")
	if sys.Sandboxed(s.Env) {
		return note + " (skipped in sandbox)", nil
	}
	if out, err := s.Env.Run(ctx, "", args[0], args[1:]...); err != nil {
		return "", fmt.Errorf("%s: %v %s", args[0], err, strings.TrimSpace(string(out)))
	}
	return note, nil
}

// Install writes the plist and starts the service, turning it back on when
// launchd has it off; in the sandbox only the file is written and the
// launchctl command is reported, never run.
func (s Service) Install(ctx context.Context) (string, error) {
	if s.Env.OS() != "darwin" {
		return "", ErrUnsupported
	}
	if temporary(s.Exe) {
		return "", errTemporary
	}
	if !sys.Sandboxed(s.Env) {
		return s.transition(ctx, "install", &localTransitionControl{s: s})
	}
	path, content := s.Definition()
	if err := state.WriteAtomic(path, []byte(content), 0o644); err != nil {
		return "", err
	}
	if err := state.WriteAtomic(wantedPath(s.StateDir), nil, 0o600); err != nil {
		return "", err
	}
	// A previous copy may still be loaded; bootstrap fails on a loaded label,
	// also while bootout, which returns early, is still taking it down.
	return s.run(ctx, "launchctl", "bootstrap", fmt.Sprintf("gui/%d", s.UID), path)
}

// Restart stages a verified definition and closes a cooperating idle service
// before replacing it. Failed starts restore the saved definition/launch state.
func (s Service) Restart(ctx context.Context) (string, error) {
	if !sys.Sandboxed(s.Env) {
		return s.transition(ctx, "restart", &localTransitionControl{s: s})
	}
	if s.Installed() && !s.Current() {
		return s.Install(ctx)
	}
	return "Restart skipped in sandbox", nil
}

// Current reports whether the installed definition is the one this ebb writes.
func (s Service) Current() bool {
	path, want := s.Definition()
	got, err := os.ReadFile(path)
	return err == nil && string(got) == want
}

// Wanted reports whether the person turned the service on and has not turned
// it off since.
func (s Service) Wanted() bool {
	_, err := os.Stat(wantedPath(s.StateDir))
	return err == nil
}

// Heal sets a wanted service up again when launchd lost it: Homebrew removes
// it on every upgrade and cannot reach launchd from its post-install sandbox,
// and a definition may name a binary that is gone. A service the person
// turned off in launchd stays off. It reports whether it did, and returns a
// failure only when it differs from the last one, so a lasting one is told once.
func (s Service) Heal(ctx context.Context) (bool, error) {
	if s.Env.OS() != "darwin" || !s.Wanted() || s.Paused() {
		return false, nil
	}
	if !s.lost(ctx) {
		s.forgetFailure()
		return false, nil
	}
	s.Automatic = true
	if _, err := s.Install(ctx); err != nil {
		if errors.Is(err, ErrPaused) {
			return false, nil
		}
		if !s.newFailure(err) {
			return false, nil
		}
		return false, err
	}
	s.forgetFailure()
	return true, nil
}

// lost: launchd has no working job for a service the person did not turn off.
// A running service needs no question to launchd.
func (s Service) lost(ctx context.Context) bool {
	path, _ := s.Definition()
	def, err := os.ReadFile(path)
	if err == nil {
		_, err = os.Stat(program(def))
	}
	if err == nil && s.Read().Running {
		return false
	}
	if s.Disabled(ctx) {
		return false
	}
	if err != nil {
		return true
	}
	_, err = s.Env.Run(ctx, "", "launchctl", "print", fmt.Sprintf("gui/%d/%s", s.UID, Label))
	return err != nil
}

var disabledLine = regexp.MustCompile(`(?m)^\s*"` + regexp.QuoteMeta(Label) + `"\s*=>\s*(disabled|true)\s*$`)

// Disabled reports whether launchd has the service turned off. Older macOS
// prints true for a disabled label.
func (s Service) Disabled(ctx context.Context) bool {
	out, err := s.Env.Run(ctx, "", "launchctl", "print-disabled", fmt.Sprintf("gui/%d", s.UID))
	return err == nil && disabledLine.Match(out)
}

func failurePath(stateDir string) string { return filepath.Join(stateDir, "service-failure") }

// newFailure records err as the last failure and reports whether it differs
// from the one before.
func (s Service) newFailure(err error) bool {
	p := failurePath(s.StateDir)
	if last, rerr := os.ReadFile(p); rerr == nil && string(last) == err.Error() {
		return false
	}
	_ = state.WriteAtomic(p, []byte(err.Error()), 0o600)
	return true
}

func (s Service) forgetFailure() { _ = os.Remove(failurePath(s.StateDir)) }

var programArg = regexp.MustCompile(`<key>ProgramArguments</key>\s*<array>\s*<string>([^<]*)</string>`)

// program is the binary a definition starts.
func program(def []byte) string {
	m := programArg.FindSubmatch(def)
	if m == nil {
		return ""
	}
	return html.UnescapeString(string(m[1]))
}

func (s Service) Uninstall(ctx context.Context) (string, error) {
	if !sys.Sandboxed(s.Env) {
		return s.transition(ctx, "uninstall", &localTransitionControl{s: s, skipConfiguration: true})
	}
	if err := os.Remove(wantedPath(s.StateDir)); err != nil && !os.IsNotExist(err) {
		return "", err
	}
	path, _ := s.Definition()
	// Not loaded is fine: removing the plist is what keeps it from coming back.
	note, _ := s.run(ctx, "launchctl", "bootout", fmt.Sprintf("gui/%d/%s", s.UID, Label))
	if err := os.Remove(path); err != nil && !os.IsNotExist(err) {
		return note, err
	}
	return note, nil
}

func (s Service) Installed() bool {
	path, _ := s.Definition()
	_, err := os.Stat(path)
	return err == nil
}
