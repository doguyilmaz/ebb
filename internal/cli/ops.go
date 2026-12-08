package cli

import (
	"fmt"
	"net/url"
	"path/filepath"
	"slices"

	"github.com/spf13/cobra"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/remote"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/units"
)

func cleanPath(p string) string { return filepath.Clean(p) }

func newApproveCmd(g *globals) *cobra.Command {
	return &cobra.Command{
		Use:   "approve <plan>",
		Short: "Review and approve a plan an AI agent made through the running ebb",
		Long:  "Shows every item of the plan as ebb sees it now and asks at the terminal. The agent runs it afterwards.",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			c, err := remote.Discover(sys.Real())
			if err != nil {
				return err
			}
			var p clean.Plan
			if err := c.Do(cmd.Context(), "GET", "/plans/"+url.PathEscape(args[0]), nil, &p); err != nil {
				return err
			}
			// What gets approved is the plan as ebb holds it, never an agent's account of it.
			if printPlan(cmd.OutOrStdout(), &p) == 0 {
				return fmt.Errorf("nothing in this plan can be done (see the reasons above)")
			}
			if !confirm(cmd.InOrStdin(), cmd.ErrOrStderr()) {
				return fmt.Errorf("not approved")
			}
			if err := c.Do(cmd.Context(), "POST", "/plans/"+url.PathEscape(args[0])+"/approve", nil, nil); err != nil {
				return err
			}
			_, err = fmt.Fprintf(cmd.OutOrStdout(), "Approved %s. The agent can run it now.\n", args[0])
			return err
		},
	}
}

func newOpsCmd(g *globals) *cobra.Command {
	var n int
	cmd := &cobra.Command{
		Use:   "ops",
		Short: "What ebb deleted, trashed or ran",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			a, err := g.app()
			if err != nil {
				return err
			}
			ops, err := a.Ops(n)
			if err != nil {
				return err
			}
			if g.json {
				return emitJSON(cmd.OutOrStdout(), ops)
			}
			var rows [][]string
			for _, op := range ops {
				rows = append(rows, []string{op.Time.Local().Format("2006-01-02 15:04"), op.Action, op.Result, units.Bytes(op.Bytes), op.Path, op.ID})
			}
			printTable(cmd.OutOrStdout(), []string{"TIME", "ACTION", "RESULT", "SIZE", "PATH", "ID"}, rows)
			for _, op := range ops {
				if op.RetainedPath != "" {
					fmt.Fprintf(cmd.OutOrStdout(), "%s remainder: %s\n", op.ID, units.Printable(op.RetainedPath))
				}
			}
			return nil
		},
	}
	cmd.Flags().IntVarP(&n, "number", "n", 50, "how many")
	return cmd
}

func newUndoCmd(g *globals) *cobra.Command {
	return &cobra.Command{
		Use:   "undo [op]",
		Short: "Put an item ebb moved to the Trash back (default: the latest)",
		Args:  cobra.MaximumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			a, err := g.app()
			if err != nil {
				return err
			}
			id := ""
			if len(args) == 1 {
				id = args[0]
			}
			if err := a.Undo(id); err != nil {
				return err
			}
			if g.json {
				return emitJSON(cmd.OutOrStdout(), map[string]bool{"restored": true})
			}
			_, err = fmt.Fprintln(cmd.OutOrStdout(), "restored; run ebb scan to refresh the numbers")
			return err
		},
	}
}

func newNoteCmd(g *globals) *cobra.Command {
	var rm bool
	cmd := &cobra.Command{
		Use:   "note <finding|path> [text]",
		Short: "Keep a note on a finding or a path; it shows in the UI and every report",
		Args:  cobra.RangeArgs(1, 2),
		RunE: func(cmd *cobra.Command, args []string) error {
			a, err := g.app()
			if err != nil {
				return err
			}
			key := ""
			if last, err := a.Last(); err == nil && slices.ContainsFunc(last.Findings, func(f finding.Finding) bool { return f.ID == args[0] }) {
				key = "finding:" + args[0]
			} else {
				abs, err := absPath(args[0])
				if err != nil {
					return err
				}
				key = "path:" + a.Links.Display(abs)
			}
			text := ""
			if len(args) == 2 && !rm {
				text = args[1]
			}
			if err := a.SetNote(key, text); err != nil {
				return err
			}
			if g.json {
				return emitJSON(cmd.OutOrStdout(), a.Notes())
			}
			return nil
		},
	}
	cmd.Flags().BoolVar(&rm, "rm", false, "remove the note")
	return cmd
}

func newIgnoreCmd(g *globals) *cobra.Command {
	var undo bool
	cmd := &cobra.Command{
		Use:   "ignore <finding>",
		Short: "Hide a finding until it grows by half",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			a, err := g.app()
			if err != nil {
				return err
			}
			if undo {
				if err := a.Unignore(args[0]); err != nil {
					return err
				}
			} else if err := a.Ignore(args[0]); err != nil {
				return err
			}
			if g.json {
				return emitJSON(cmd.OutOrStdout(), a.Ignores())
			}
			return nil
		},
	}
	cmd.Flags().BoolVar(&undo, "undo", false, "show it again")
	return cmd
}

func newProtectCmd(g *globals) *cobra.Command {
	cmd := &cobra.Command{Use: "protect", Short: "Paths ebb must never remove (globs, ~ allowed)"}
	change := func(add bool) func(*cobra.Command, []string) error {
		return func(cmd *cobra.Command, args []string) error {
			a, err := g.app()
			if err != nil {
				return err
			}
			updated, err := a.EditSettings(func(s api.Settings) (api.Settings, error) {
				if add {
					if !slices.Contains(s.Protect, args[0]) {
						s.Protect = append(s.Protect, args[0])
					}
				} else {
					s.Protect = slices.DeleteFunc(s.Protect, func(p string) bool { return p == args[0] })
				}
				return s, nil
			})
			if err != nil {
				return err
			}
			if g.json {
				return emitJSON(cmd.OutOrStdout(), updated.Protect)
			}
			return nil
		}
	}
	cmd.AddCommand(
		&cobra.Command{Use: "add <glob>", Args: cobra.ExactArgs(1), RunE: change(true)},
		&cobra.Command{Use: "rm <glob>", Args: cobra.ExactArgs(1), RunE: change(false)},
		&cobra.Command{Use: "ls", Args: cobra.NoArgs, RunE: func(cmd *cobra.Command, _ []string) error {
			a, err := g.app()
			if err != nil {
				return err
			}
			protect := a.Settings().Protect
			if g.json {
				return emitJSON(cmd.OutOrStdout(), protect)
			}
			for _, p := range protect {
				fmt.Fprintln(cmd.OutOrStdout(), p)
			}
			return nil
		}},
	)
	return cmd
}
