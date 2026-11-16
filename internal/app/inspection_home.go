package app

import (
	"errors"
	"os"
	"path/filepath"

	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
)

var errInspectionHomeChanged = errors.New("the home folder changed while its scan was being analyzed; scan again")

// inspectionEnvironment reconciles the configured home's spelling with the
// scanned tree. It changes only home-relative analysis/read projections, not the application's
// environment, catalog observations, scan binding or removal protections.
// Literal rule paths remain literal. No children are traversed or resolved here.
func (a *App) inspectionEnvironment(t *tree.Tree) (sys.Env, func() error) {
	unchanged := func() error { return nil }
	home := a.Env.Home()
	if !filepath.IsAbs(home) {
		return a.Env, unchanged
	}
	root, namedHome := t.RootPath(), a.Links.Real(home)
	if _, found := t.Lookup(namedHome); found || within(root, namedHome) {
		return a.Env, unchanged
	}
	before, err := os.Stat(home)
	if err != nil || !before.IsDir() {
		return a.Env, unchanged
	}
	resolved, err := filepath.EvalSymlinks(home)
	if err != nil || resolved == home {
		return a.Env, unchanged
	}
	treeHome := a.Links.Real(resolved)
	if _, found := t.Lookup(treeHome); !found && !within(root, treeHome) {
		return a.Env, unchanged
	}
	validate := func() error {
		for _, path := range []string{home, resolved} {
			current, err := os.Stat(path)
			if err != nil || !current.IsDir() || !os.SameFile(before, current) {
				return errInspectionHomeChanged
			}
		}
		return nil
	}
	return sys.Override(a.Env, map[string]string{sys.HomeEnv: resolved}), validate
}
