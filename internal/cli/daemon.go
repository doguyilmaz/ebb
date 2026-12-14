package cli

import (
	"context"
	"fmt"
	"os"
	"os/signal"
	"syscall"

	"github.com/spf13/cobra"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/appkit"
	"github.com/doguyilmaz/ebb/internal/daemon"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/svc"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func newDaemonCmd(g *globals) *cobra.Command {
	cmd := &cobra.Command{
		Use:   "daemon",
		Short: "Keep ebb running in the background: the window, fresh scans and low space warnings",
		Long: "The background service starts at login and serves ebb's window and API. While the Mac is on power and " +
			"nobody uses it, it updates the last scan (at most every half hour, a full scan weekly), and it warns once " +
			"when free space drops below the limit in settings.",
	}
	act := func(use, short, done string, fn func(svc.Service, context.Context) (string, error)) *cobra.Command {
		var changeID string
		var expectedReview string
		var transitionFD int
		action := &cobra.Command{
			Use:   use,
			Short: short,
			Args:  cobra.NoArgs,
			RunE: func(cmd *cobra.Command, _ []string) error {
				service := svc.Local(sys.Real())
				service.ChangeID, service.TransitionFD = changeID, transitionFD
				service.ReviewToken = expectedReview
				note, err := fn(service, cmd.Context())
				if err != nil {
					return err
				}
				if g.verbose && note != "" {
					fmt.Fprintln(cmd.ErrOrStderr(), note)
				}
				if g.json {
					return emitJSON(cmd.OutOrStdout(), service.ChangeStatus())
				}
				fmt.Fprintln(cmd.OutOrStdout(), done)
				return nil
			},
		}
		action.Flags().StringVar(&changeID, "change-id", "", "internal service change identifier")
		action.Flags().IntVar(&transitionFD, "transition-fd", 0, "inherited service transition descriptor")
		action.Flags().StringVar(&expectedReview, "expected-review", "", "reviewed service setup fingerprint")
		_ = action.Flags().MarkHidden("change-id")
		_ = action.Flags().MarkHidden("transition-fd")
		_ = action.Flags().MarkHidden("expected-review")
		return action
	}
	status := &cobra.Command{
		Use:   "status",
		Short: "Whether the service is set up and running, and what it did last",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			env := sys.Real()
			st := svc.Local(env).Read()
			out := cmd.OutOrStdout()
			if g.json {
				return emitJSON(out, st)
			}
			now := env.Now()
			state := "not running"
			switch {
			case !st.Supported:
				state = "only on macOS"
			case st.Paused:
				state = "paused (resume with ebb daemon start)"
			case st.Waiting:
				state = "waiting for the ebb serving the window to close"
			case st.Running:
				state = fmt.Sprintf("running (pid %d, since %s)", st.PID, ago(st.Started, now))
			}
			installed := "no (ebb daemon install)"
			if st.Installed {
				installed = "yes, starts at login"
			}
			work := "-"
			if st.LastWork != "" {
				work = st.LastWork + " scan, " + ago(st.LastWorkAt, now)
			}
			printTable(out, []string{"", ""}, [][]string{
				{"Installed", installed}, {"State", state}, {"Last check", ago(st.LastCheck, now)},
				{"Last scan", work}, {"Last warning", ago(st.LastAlert, now)}, {"Log", st.Log},
			})
			if st.Error != "" {
				fmt.Fprintln(out, "Problem:", st.Error)
			}
			return nil
		},
	}
	run := &cobra.Command{
		Use:    "run",
		Short:  "Run the service in this terminal (launchd runs this)",
		Args:   cobra.NoArgs,
		Hidden: true,
		RunE: func(cmd *cobra.Command, _ []string) error {
			a, err := g.app()
			if err != nil {
				return err
			}
			ctx, stop := signal.NotifyContext(cmd.Context(), os.Interrupt, syscall.SIGTERM)
			defer stop()
			opt := daemon.Options{Version: Version, Out: cmd.OutOrStdout()}
			if !appkit.Bundled() {
				return daemon.Run(ctx, a, opt)
			}
			// From ebb.app the main thread belongs to AppKit, which never returns: the service runs beside it.
			go func() {
				code := 0
				if err := daemon.Run(ctx, a, opt); err != nil {
					fmt.Fprintln(cmd.ErrOrStderr(), "error:", err)
					code = 1
				}
				os.Exit(code)
			}()
			appkit.Run(func() {
				if err := daemon.OpenWindow(context.Background(), a); err != nil {
					fmt.Fprintln(cmd.ErrOrStderr(), "open the window:", err)
				}
			})
			return nil
		},
	}
	var expectedReview string
	changeCommand := &cobra.Command{Use: "change <install|restart|uninstall|recover>", Hidden: true, Args: cobra.ExactArgs(1), RunE: func(cmd *cobra.Command, args []string) error {
		service := svc.Local(sys.Real())
		service.ReviewToken = expectedReview
		change, err := service.StartChange(args[0])
		if err != nil {
			return err
		}
		return emitJSON(cmd.OutOrStdout(), change)
	}}
	changeCommand.Flags().StringVar(&expectedReview, "expected-review", "", "reviewed service setup fingerprint")
	_ = changeCommand.Flags().MarkHidden("expected-review")
	cmd.AddCommand(changeCommand,
		&cobra.Command{Use: "review <install|restart|uninstall|recover>", Hidden: true, Args: cobra.ExactArgs(1), RunE: func(cmd *cobra.Command, args []string) error {
			ctx, stop := signal.NotifyContext(cmd.Context(), os.Interrupt, syscall.SIGTERM)
			defer stop()
			review, err := svc.Local(sys.Real()).Review(ctx, args[0])
			if err != nil {
				return err
			}
			return emitJSON(cmd.OutOrStdout(), review)
		}},
		&cobra.Command{Use: "validate-service", Hidden: true, Args: cobra.NoArgs, RunE: func(*cobra.Command, []string) error { _, err := g.app(); return err }},
		&cobra.Command{Use: "candidate", Hidden: true, Args: cobra.NoArgs, RunE: func(cmd *cobra.Command, _ []string) error {
			return emitJSON(cmd.OutOrStdout(), api.ServiceCandidate{Version: Version, OS: sys.Real().OS(), Arch: sys.Real().Arch(), Capabilities: []string{state.ServiceTransitionCapability}})
		}},
		act("install", "Start ebb at login and keep it running", "ebb now runs in the background. Open it with: ebb open", svc.Service.Install),
		act("stop", "Pause the background service until next login", "Paused until next login. Resume with: ebb daemon start", svc.Service.Stop),
		act("start", "Resume the installed background service", "The background service is running.", svc.Service.Start),
		act("restart", "Restart the service, for example after an upgrade", "Restarted.", svc.Service.Restart),
		act("uninstall", "Stop the service and remove it from login", "The background service is gone.", svc.Service.Uninstall),
		act("recover", "Restore the setup saved by an unfinished service change", "Previous background service restored.", svc.Service.Recover),
		status, run,
	)
	return cmd
}

// healService sets the background service up again when the person had it on
// and an upgrade or a move took it away. Homebrew runs post-install steps in a
// sandbox that cannot reach launchd, so ebb does it the next time it runs.
// open and serve start ebb themselves and the daemon commands manage the service.
func healService(cmd *cobra.Command, verbose bool) {
	for c := cmd; c != nil; c = c.Parent() {
		if n := c.Name(); n == "daemon" || n == "open" || n == "serve" {
			return
		}
	}
	env := sys.Real()
	if sys.Sandboxed(env) {
		return
	}
	if _, err := svc.Local(env).Heal(cmd.Context()); err != nil {
		fmt.Fprintln(cmd.ErrOrStderr(), "ebb's background service stopped and could not start again. Turn it back on with: ebb daemon install")
		if verbose {
			fmt.Fprintln(cmd.ErrOrStderr(), err)
		}
	}
}
