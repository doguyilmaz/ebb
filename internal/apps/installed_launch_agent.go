package apps

import (
	"context"
	"errors"

	"github.com/doguyilmaz/ebb/internal/sys"
)

func (p launchAgentProof) prepareTrash(ctx context.Context, env sys.Env, bundle Bundle, shared string) (bool, error) {
	if !p.simpleSession {
		return false, errors.New("this configuration uses a session or launch option that needs separate verification")
	}
	checkIdentity := func(ctx context.Context) error {
		if err := bundle.Revalidate(ctx); err != nil {
			return err
		}
		if err := p.program.Revalidate(ctx); err != nil {
			return err
		}
		return checkLaunchAgentFile(ctx, p.configuration)
	}
	recheck := func(ctx context.Context) error {
		if err := checkLaunchAgentDefinition(ctx, p.configuration, p.digest, p.label, shared); err != nil {
			return err
		}
		return checkIdentity(ctx)
	}
	stopped, err := sys.PrepareLaunchAgentTrash(ctx, env, p.label, p.configuration.ResolvedPath(), p.invocation, recheck)
	if err != nil {
		return stopped, err
	}
	return stopped, checkIdentity(ctx)
}
