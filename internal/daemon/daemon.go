// Package daemon is ebb's background service: it serves the window and the
// API, follows what changes on disk, keeps the last scan fresh while nobody
// uses the Mac and warns when free space runs low.
package daemon

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"sync"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/config"
	"github.com/doguyilmaz/ebb/internal/server"
	"github.com/doguyilmaz/ebb/internal/server/assets"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/svc"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/units"
	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/window"
)

type Options struct {
	Version string
	Port    int           // 0: from the config
	Every   time.Duration // between checks; 0: five minutes
	Out     io.Writer     // log lines; launchd sends them to daemon.log
}

const maxLog = 5 << 20

type daemon struct {
	a     *app.App
	s     *server.Server
	opt   Options
	dir   string
	st    api.Daemon
	alert Alert
	// access reports Full Disk Access; tests replace it.
	access func(home string) bool
	// changes says what the watcher knows; tests replace it, nil means the app's.
	changes func() *api.Changes
	// logMu keeps lines whole: a scan reports how it ended from its own goroutine.
	logMu sync.Mutex
}

// ErrRunning: one service per state folder, or two would scan and serve at once.
var ErrRunning = errors.New("the background service is already running")

// Run serves until ctx is done. While another ebb holds the window (an
// `ebb serve` in a terminal) it waits for that to close instead of exiting,
// which launchd would answer by starting it again at once.
func Run(ctx context.Context, a *app.App, opt Options) error {
	env := a.Env
	lease, err := state.TryLease(filepath.Join(sys.StateDir(env), "daemon.lock"))
	if errors.Is(err, state.ErrLeaseBusy) {
		return ErrRunning
	}
	if err != nil {
		return err
	}
	defer lease.Close()
	d := &daemon{a: a, opt: opt, dir: sys.StateDir(env), st: api.Daemon{PID: os.Getpid(), Exe: realExe(), Started: env.Now(), Version: opt.Version, Capabilities: []string{state.ServiceTransitionCapability}}, access: volume.HasFullDiskAccess}
	service := svc.Local(env)
	if cur := service.Read(); cur.Running && cur.PID != os.Getpid() {
		return ErrRunning
	}
	if err := service.OnDaemonLaunch(); err != nil {
		return fmt.Errorf("clear service pause: %w", err)
	}
	if d.opt.Every == 0 {
		d.opt.Every = 5 * time.Minute
	}
	if d.opt.Out == nil {
		d.opt.Out = io.Discard
	}
	svc.TrimLog(d.dir, maxLog)
	a.SetChangesUnknownHandler(d.logFull)
	defer func() {
		d.st.PID, d.st.Waiting = 0, false
		d.save()
	}()
	owner, err := d.claimWindow(ctx)
	if err != nil {
		return err
	}
	if owner == nil {
		return nil
	}
	defer owner.Close()
	port := opt.Port
	if port == 0 {
		port = a.Config().Server.Port
	}
	d.s = server.New(a, opt.Version, owner.Token())
	// Discovery must never advertise a serving daemon before its identity and
	// transition capability exist. A failed status write is a failed startup.
	if err := svc.WriteStatus(d.dir, d.st); err != nil {
		return fmt.Errorf("record background service before serving: %w", err)
	}
	runCtx, stopRun := context.WithCancel(ctx)
	defer stopRun()
	served := make(chan error, 1)
	go func() {
		served <- owner.Serve(runCtx, d.s, fmt.Sprintf("127.0.0.1:%d", port), true, func(string) {
			d.logf("serving on 127.0.0.1:%d", port)
		})
	}()
	watchDone := make(chan struct{})
	go func() { defer close(watchDone); a.Watch(runCtx) }()
	defer func() {
		stopRun()
		<-a.BeginShutdown()
		<-watchDone
	}()
	// The first check waits a round, so the change watcher has caught up.
	tick := time.NewTicker(d.opt.Every)
	defer tick.Stop()
	for {
		select {
		case <-ctx.Done():
			<-served
			return nil
		case err := <-served:
			stopRun()
			<-a.BeginShutdown()
			<-watchDone
			if ctx.Err() != nil || err == nil {
				return nil
			}
			d.st.Error = "could not serve the window: " + err.Error()
			d.save()
			d.logf("%s", d.st.Error)
			// launchd starts it again right away; a pause keeps a busy port from flooding the log.
			select {
			case <-ctx.Done():
			case <-time.After(time.Minute):
			}
			return err
		case <-tick.C:
			d.check(ctx)
		}
	}
}

func (d *daemon) claimWindow(ctx context.Context) (*server.EngineOwner, error) {
	for d.waitForWindow(ctx) {
		owner, err := server.OpenEngine(d.a.Env)
		if !errors.Is(err, server.ErrEngineOwned) {
			return owner, err
		}
		// Another process can claim the engine before publishing discovery.
		// Stay a waiting daemon; never rewrite that owner's token or record.
		d.st.Waiting = true
		d.save()
		select {
		case <-ctx.Done():
			return nil, nil
		case <-time.After(200 * time.Millisecond):
		}
	}
	return nil, nil
}

func (d *daemon) waitForWindow(ctx context.Context) bool {
	for {
		if _, live := server.Live(d.a.Env); !live {
			d.st.Waiting = false
			return true
		}
		if !d.st.Waiting {
			d.st.Waiting = true
			d.save()
			d.logf("another ebb serves the window; waiting for it to close")
		}
		select {
		case <-ctx.Done():
			return false
		case <-time.After(time.Minute):
		}
	}
}

func (d *daemon) check(ctx context.Context) {
	env := d.a.Env
	cfg, err := config.Load(env)
	if err != nil {
		cfg = d.a.Config()
	}
	now := env.Now()
	d.st.LastCheck = now
	defer d.save()
	if f, ok := free(env.Home()); ok && cfg.Daemon.LowSpaceGB > 0 && d.alert.Check(f, uint64(cfg.Daemon.LowSpaceGB)*1e9) {
		d.st.LastAlert = now
		if err := notify(ctx, env, fmt.Sprintf("Only %s left on this Mac. Open ebb to see what can go.", units.Bytes(f))); err != nil {
			d.logf("low space notification: %v", err)
		}
	}
	// Without Full Disk Access a scan makes macOS ask about each protected
	// folder, and a background scan runs while nobody is there to answer.
	if !cfg.Daemon.Scans || !d.access(env.Home()) {
		return
	}
	last, err := d.a.Last()
	if err != nil {
		return
	}
	c := Conditions{Now: now, LastScan: last.Meta.Time, LastFull: d.lastFull(last), LastTry: d.st.LastWorkAt, OnAC: onAC(ctx, env), Idle: idle(ctx, env), Lost: true}
	why := "ebb was not following what changed"
	if ch := d.followed(); ch != nil {
		c.Changed, c.Pending, c.Lost, why = ch.Folders, !ch.Ready, ch.Lost, ch.LostWhy
	}
	work := NextWork(c)
	if work == Nothing {
		return
	}
	var previous map[string]bool
	if cfg.Daemon.NotifySuggestions && len(last.Errors) == 0 {
		previous = d.suggestions(last.Meta.ID)
	}
	opt := app.ScanOptions{Root: last.Meta.Root, ExpectedRootIdentity: last.Meta.RootIdentity, Gentle: true, Full: work == Full}
	err = d.s.StartScan(opt, func(result *app.ScanResult, err error) {
		d.scanEnded(work, err)
		if err != nil || result == nil || previous == nil || ctx.Err() != nil || len(result.Errors) != 0 ||
			result.Meta.Root != opt.Root || result.Meta.RootIdentity != opt.ExpectedRootIdentity {
			return
		}
		if count := newSuggestions(previous, d.suggestions(result.Meta.ID)); count > 0 {
			message := "A new cleanup suggestion is ready to review."
			if count > 1 {
				message = fmt.Sprintf("%d new cleanup suggestions are ready to review.", count)
			}
			if err := notify(ctx, env, message); err != nil {
				d.logf("cleanup notification: %v", err)
			}
		}
	})
	if errors.Is(err, app.ErrScanRunning) || errors.Is(err, app.ErrCleaning) || errors.Is(err, app.ErrSearching) || errors.Is(err, app.ErrShuttingDown) || errors.Is(err, app.ErrWorkBusy) || errors.Is(err, app.ErrHandoffPreparing) || errors.Is(err, app.ErrServiceChanging) {
		return
	}
	if err != nil {
		d.logf("%s scan: %v", work, err)
		return
	}
	d.st.LastWork, d.st.LastWorkAt = work.String(), now
	// A full scan takes minutes: the log says why one was needed.
	if work == Full && c.Lost && why != "" {
		d.logFull(why)
		return
	}
	d.logf("%s scan started", work)
}

func (d *daemon) suggestions(scanID string) map[string]bool {
	report, err := d.a.Findings("", 0, false)
	if err != nil || report.ScanID != scanID || scanID == "" {
		return nil
	}
	return reviewableSuggestions(report.Findings)
}

func reviewableSuggestions(findings []api.FindingView) map[string]bool {
	ids := make(map[string]bool)
	for _, item := range findings {
		if item.ID == "" || item.Ignored || !item.Actionable() {
			continue
		}
		if item.Protection != nil && item.Protection.KeptLocations >= len(item.Targets) {
			continue
		}
		ids[item.ID] = true
	}
	return ids
}

func newSuggestions(previous, current map[string]bool) int {
	if previous == nil {
		return 0
	}
	count := 0
	for id := range current {
		if !previous[id] {
			count++
		}
	}
	return count
}

func (d *daemon) followed() *api.Changes {
	if d.changes != nil {
		return d.changes()
	}
	return d.a.Changes()
}

// scanEnded logs why a background scan failed, so the log tells a scan that
// keeps failing from one that keeps running. A stopped scan is someone's
// choice, not a failure.
func (d *daemon) scanEnded(work Work, err error) {
	if err != nil && !errors.Is(err, app.ErrScanStopped) {
		d.logf("%s scan failed: %v", work, err)
	}
}

// lastFull is when root was last read in full; never means now.
func (d *daemon) lastFull(last *app.ScanResult) time.Time {
	if !last.Meta.Incremental {
		return last.Meta.Time
	}
	metas, _ := d.a.History.List()
	for _, m := range metas {
		if !m.Incremental && m.Root == last.Meta.Root {
			return m.Time
		}
	}
	return time.Time{}
}

func (d *daemon) logFull(why string) { d.logf("full scan started (changes unknown: %s)", why) }

func (d *daemon) save() { _ = svc.WriteStatus(d.dir, d.st) }

func (d *daemon) logf(format string, args ...any) {
	d.logMu.Lock()
	defer d.logMu.Unlock()
	fmt.Fprintf(d.opt.Out, "%s %s\n", time.Now().Format(time.RFC3339), fmt.Sprintf(format, args...))
}

// realExe resolves links: macOS grants Full Disk Access to the file itself.
func realExe() string {
	exe, err := os.Executable()
	if err != nil {
		return ""
	}
	if real, err := filepath.EvalSymlinks(exe); err == nil {
		return real
	}
	return exe
}

// OpenWindow opens the window connected to the ebb serving it, the way ebb
// open does: for a notification click or ebb.app opened again.
func OpenWindow(ctx context.Context, a *app.App) error {
	if assets.Native {
		return window.OpenDesktop(ctx, a.Env)
	}
	st, ok := server.Live(a.Env)
	if !ok {
		return errors.New("ebb is not serving the window")
	}
	token, err := server.LoadOrCreateToken(a.Env)
	if err != nil {
		return err
	}
	cfg, err := config.Load(a.Env)
	if err != nil {
		cfg = a.Config()
	}
	origin, err := window.Target(ctx, a.Env, cfg.Server.WebOrigins, "")
	if err != nil {
		return err
	}
	link, err := window.Link(a, origin, st.Port, token)
	if err != nil {
		return err
	}
	return window.Open(a.Env, link)
}
