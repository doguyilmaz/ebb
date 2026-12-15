//go:build ebb_desktop

// The app owns this helper. It has no terminal, web or service commands.
package main

import (
	"context"
	"errors"
	"fmt"
	"os"
	"os/signal"
	"syscall"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/server"
	"github.com/doguyilmaz/ebb/internal/sys"
)

var version = "dev"

func run() error {
	if len(os.Args) != 2 || os.Args[1] != "desktop" {
		return errors.New("open ebb.app to start this engine")
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	env := sys.Real()
	owner, err := server.OpenEngine(env)
	if err != nil {
		return err
	}
	defer owner.Close()
	a, err := app.New(env)
	if err != nil {
		return err
	}
	return owner.RunDesktop(ctx, a, version, func() { fmt.Println("ready") })
}
func main() {
	if err := run(); err != nil {
		if errors.Is(err, server.ErrEngineOwned) {
			os.Exit(75)
		}
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
