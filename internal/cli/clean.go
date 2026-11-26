package cli

import (
	"bufio"
	"context"
	"fmt"
	"io"
	"os"
	"os/signal"
	"slices"
	"strings"
	"syscall"

	"github.com/spf13/cobra"

	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/units"
)

func newCleanCmd(g *globals) *cobra.Command {
	var preset string
	var paths []string
	var dry, yes bool
	cmd := &cobra.Command{
		Use:   "clean [finding|category]...",
		Short: "Plan, review and carry out a cleanup",
		Long: "Picks findings by ID (see ebb findings) or category, a preset, or paths, shows exactly what will happen,\n" +
			"and asks before doing it. --yes skips the question only when everything can be rebuilt by its tool.",
		RunE: func(cmd *cobra.Command, args []string) error {
			a, err := g.app()
			if err != nil {
				return err
			}
			req, err := cleanRequest(a, args, preset, paths)
			if err != nil {
				return err
			}
			return runPlan(cmd, a, req, dry, yes)
		},
	}
	f := cmd.Flags()
	f.StringVar(&preset, "preset", "", "a preset: dev-caches, simulators, stale-projects, logs, installers, all-regenerable")
	f.StringArrayVar(&paths, "path", nil, "a folder or file to remove (to the Trash unless a finding says otherwise)")
	f.BoolVar(&dry, "dry-run", false, "only show the plan")
	f.BoolVar(&yes, "yes", false, "do not ask when every item can be rebuilt by its tool")
	return cmd
}

// runPlan shows a plan, asks unless told not to (and then only when everything
// can be rebuilt), and carries it out.
func runPlan(cmd *cobra.Command, a *app.App, req clean.Request, dry, yes bool) error {
	p, err := a.Plan(req)
	if err != nil {
		return err
	}
	out := cmd.OutOrStdout()
	runnable := printPlan(out, p)
	if dry {
		return nil
	}
	if runnable == 0 {
		return fmt.Errorf("nothing in this plan can be done (see the reasons above)")
	}
	if !(yes && !p.NeedsApproval) && !confirm(cmd.InOrStdin(), cmd.ErrOrStderr()) {
		return fmt.Errorf("this plan needs your confirmation: answer y in a terminal, or approve it in the UI")
	}
	if _, err := a.Approve(p.ID); err != nil {
		return err
	}
	// Finish and log a file operation before stopping. A second signal still
	// exits immediately if the operation cannot finish.
	ctx, stop := signal.NotifyContext(cmd.Context(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	context.AfterFunc(ctx, stop)
	res, err := a.Execute(ctx, p.ID, func(e clean.Event) {
		switch e.State {
		case "done":
			fmt.Fprintf(out, "  done     %s\n", units.Printable(e.Path))
		case "refused", "failed":
			fmt.Fprintf(out, "  %-8s %s: %s\n", e.State, units.Printable(e.Path), units.Printable(e.Err))
			if e.RetainedPath != "" {
				fmt.Fprintf(out, "           Recorded remainder: %s\n", units.Printable(e.RetainedPath))
			}
		}
	})
	if err != nil {
		return err
	}
	fmt.Fprintf(out, "Freed about %s: %d done, %d refused, %d failed.\n", units.Bytes(res.Freed), res.Done, res.Refused, res.Failed)
	if slices.ContainsFunc(p.Items, func(it clean.Item) bool { return it.Action.Kind == "trash" }) {
		fmt.Fprintln(out, "Items moved to the Trash free their space when the Trash is emptied; ebb undo puts the last one back.")
	}
	return nil
}

func cleanRequest(a *app.App, args []string, preset string, paths []string) (clean.Request, error) {
	req := clean.Request{Preset: preset, Source: "cli"}
	last, err := a.Last()
	if err != nil {
		return req, err
	}
	findings := a.View(last).Findings
	for _, arg := range args {
		found := false
		for _, f := range findings {
			if f.ID == arg || f.Category == arg {
				req.FindingIDs = append(req.FindingIDs, f.ID)
				found = true
			}
		}
		if !found {
			return req, fmt.Errorf("unknown finding or category %q (see ebb findings)", arg)
		}
	}
	for _, p := range paths {
		abs, err := absPath(p)
		if err != nil {
			return req, err
		}
		req.Paths = append(req.Paths, a.Links.Display(abs))
	}
	return req, nil
}

func printPlan(w io.Writer, p *clean.Plan) int {
	var rows [][]string
	runnable := 0
	for _, it := range p.Items {
		state := "ok"
		switch {
		case it.Blocked != "":
			state = "blocked"
		case it.Action.Kind == "manual":
			state = "manual"
		default:
			runnable++
		}
		what := it.Action.Kind
		if it.Action.Kind == "command" {
			what = strings.Join(it.Command, " ")
		}
		rows = append(rows, []string{state, what, units.Bytes(it.Bytes), string(it.Safety), it.Path})
	}
	printTable(w, []string{"STATE", "ACTION", "SIZE", "SAFETY", "PATH"}, rows)
	for _, it := range p.Items {
		path := units.Printable(it.Path)
		for _, warn := range it.Warnings {
			fmt.Fprintf(w, "note: %s: %s\n", path, units.Printable(warn))
		}
		if it.Blocked != "" {
			fmt.Fprintf(w, "blocked: %s: %s\n", path, units.Printable(it.Blocked))
		}
		if it.Action.Kind == "manual" && it.Action.Hint != "" {
			fmt.Fprintf(w, "manual: %s: %s\n", path, units.Printable(it.Action.Hint))
		}
	}
	fmt.Fprintf(w, "Plan %s: %d to do, about %s.\n", p.ID, runnable, units.Bytes(p.Bytes))
	return runnable
}

// confirm asks a person on stderr; no answer means no. An answer piped in (by
// a script or an agent) does not count, except in a sandbox on a home of its
// own, where nothing real can be touched.
func confirm(in io.Reader, errOut io.Writer) bool {
	if f, ok := in.(*os.File); ok && !sys.Isolated(sys.Real()) {
		if fi, err := f.Stat(); err != nil || fi.Mode()&os.ModeCharDevice == 0 {
			fmt.Fprintln(errOut, "ebb asks this at a terminal only.")
			return false
		}
	}
	fmt.Fprint(errOut, "Proceed? [y/N] ")
	line, err := bufio.NewReader(in).ReadString('\n')
	if err != nil && line == "" {
		fmt.Fprintln(errOut)
		return false
	}
	a := strings.ToLower(strings.TrimSpace(line))
	return a == "y" || a == "yes"
}

func absPath(p string) (string, error) {
	if strings.HasPrefix(p, "~/") {
		home, err := os.UserHomeDir()
		if h := os.Getenv("EBB_HOME"); h != "" {
			home, err = h, nil
		}
		if err != nil {
			return "", err
		}
		p = home + p[1:]
	}
	if !strings.HasPrefix(p, "/") {
		wd, err := os.Getwd()
		if err != nil {
			return "", err
		}
		p = wd + "/" + p
	}
	return cleanPath(p), nil
}
