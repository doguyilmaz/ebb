package app

import (
	"context"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/apps"
)

// Apps lists the apps the last scan saw, biggest first, each with what it
// keeps in the Library.
func (a *App) Apps(ctx context.Context) (api.AppsResponse, error) {
	r, err := a.Last()
	if err != nil {
		return api.AppsResponse{}, err
	}
	env, validateHome := a.inspectionEnvironment(r.Tree)
	if err := validateHome(); err != nil {
		return api.AppsResponse{}, err
	}
	list, _ := apps.Source{Env: env, Tree: r.Tree, Links: a.Links}.Installed(ctx)
	if len(list) > 0 {
		protection := findingProtection{policy: a.browseProtection(), tree: r.Tree, links: a.Links}
		for i := range list {
			if err := ctx.Err(); err != nil {
				return api.AppsResponse{}, err
			}
			app := &list[i]
			app.Protection = protection.reason(app.Path)
			for j := range app.Leftovers {
				target := &app.Leftovers[j]
				target.Protection = protection.reason(target.Path)
			}
		}
	}
	if err := validateHome(); err != nil {
		return api.AppsResponse{}, err
	}
	out := api.AppsResponse{Apps: list}
	if list == nil {
		out.Apps = []apps.App{}
		if _, ok := r.Tree.Lookup(a.Links.Real("/Applications")); !ok {
			out.Note = "The last scan did not include Applications: scan the whole disk to see your apps."
		}
	}
	return out, nil
}
