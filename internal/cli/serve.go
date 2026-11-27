package cli

import (
	"context"
	"fmt"
	"os"
	"os/signal"
	"syscall"

	"github.com/spf13/cobra"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/server"
	"github.com/doguyilmaz/ebb/internal/window"
)

func newServeCmd(g *globals) *cobra.Command {
	var port int
	var open bool
	cmd := &cobra.Command{
		Use:   "serve",
		Short: "Run the local web UI and API on 127.0.0.1",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			notifyDesktop := !open && os.Getenv("EBB_NATIVE_READY_NOTIFY") == "1"
			a, err := g.app()
			if err != nil {
				return err
			}
			if st, ok := server.Live(a.Env); ok {
				if notifyDesktop {
					fmt.Fprintln(cmd.OutOrStdout(), "ready")
					return nil
				}
				token, err := server.LoadOrCreateToken(a.Env)
				if err != nil {
					return err
				}
				url := st.URL() + "/#token=" + token
				fmt.Fprintf(cmd.OutOrStdout(), "ebb is already running: %s\n", url)
				if open {
					return window.Open(a.Env, url)
				}
				return nil
			}
			if port == 0 {
				port = a.Config().Server.Port
			}
			return serveHere(cmd, a, port, func(url string) {
				if notifyDesktop {
					fmt.Fprintln(cmd.OutOrStdout(), "ready")
					return
				}
				fmt.Fprintf(cmd.OutOrStdout(), "ebb is running: %s\nPress Ctrl-C or close this terminal to stop it. To keep it running in the background: ebb daemon install\n", url)
				if open {
					_ = window.Open(a.Env, url)
				}
			})
		},
	}
	cmd.Flags().IntVar(&port, "port", 0, "port on 127.0.0.1 (default from config, 47340)")
	cmd.Flags().BoolVar(&open, "open", false, "open the UI in the browser")
	return cmd
}

// serveHere runs the window and the API in this process until it is stopped.
func serveHere(cmd *cobra.Command, a *app.App, port int, ready func(url string)) error {
	owner, err := server.OpenEngine(a.Env)
	if err != nil {
		return err
	}
	defer owner.Close()
	ctx, stop := signal.NotifyContext(cmd.Context(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	context.AfterFunc(ctx, stop)
	s := server.New(a, Version, owner.Token())
	watchDone := make(chan struct{})
	go func() { defer close(watchDone); a.Watch(ctx) }()
	defer func() {
		stop()
		<-a.BeginShutdown()
		<-watchDone
	}()
	return owner.Serve(ctx, s, fmt.Sprintf("127.0.0.1:%d", port), false, ready)
}
