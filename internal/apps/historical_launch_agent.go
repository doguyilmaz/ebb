package apps

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"time"

	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/walk"
)

type historicalLaunchAgent struct {
	observedLaunchAgent
	label, shared string
	absence       *AbsentApplication
}

func checkLaunchAgentFile(ctx context.Context, configuration walk.InspectionLocation) error {
	path := configuration.ResolvedPath()
	for _, name := range []string{filepath.Dir(path), path} {
		file, _, err := openRelatedObject(ctx, name, name != path)
		if err != nil {
			return err
		}
		info, statErr := file.Stat()
		noACL := noLaunchAgentACL(file.Fd())
		file.Close()
		if statErr != nil {
			return statErr
		}
		id, err := identity(info)
		if err != nil || !noACL || id.owner != uint32(os.Getuid()) || info.Mode().Perm()&0022 != 0 ||
			(name == path && (!info.Mode().IsRegular() || id.links != 1 || !configuration.MatchesObject(id.device, id.inode))) ||
			(name != path && !info.IsDir()) {
			return errors.New("the configuration or its folder is not private to this account")
		}
	}
	return configuration.Revalidate(ctx)
}

func checkLaunchAgentDefinition(ctx context.Context, configuration walk.InspectionLocation, digest [32]byte, label, shared string) error {
	ctx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()
	path := configuration.ResolvedPath()
	found := false
	visit := func(other string, definition launchAgentDefinition) error {
		if definition.reference.Label == label {
			if other != path {
				return errors.New("another configuration now uses this service label")
			}
			found = definition.digest == digest && definition.configuration.SameObject(configuration)
		}
		return nil
	}
	if err := visitLaunchAgentDefinitions(ctx, filepath.Dir(path), visit); err != nil {
		return err
	}
	if !found {
		return errors.New("the reviewed service configuration changed")
	}
	if shared != "" {
		return visitLaunchAgentDefinitions(ctx, shared, visit)
	}
	return nil
}

// checkBeforeTrash is retained by one selected item. It rechecks the app
// catalogue even when an earlier item shared a batch's earlier check.
func (p historicalLaunchAgent) checkBeforeTrash(ctx context.Context) error {
	if err := p.absence.Revalidate(ctx); err != nil {
		return err
	}
	if err := checkLaunchAgentFile(ctx, p.configuration); err != nil {
		return err
	}
	if err := checkLaunchAgentDefinition(ctx, p.configuration, p.digest, p.label, p.shared); err != nil {
		return err
	}
	if sys.LaunchAgentRegistration(ctx, p.absence.env, p.label) != sys.LaunchAgentNotRegistered {
		return errors.New("the service is registered or its current registration could not be verified")
	}
	if err := checkLaunchAgentFile(ctx, p.configuration); err != nil {
		return err
	}
	return p.absence.CheckLocation(ctx)
}

func (c *RelatedCandidates) checkHistoricalLaunchAgents(ctx context.Context, pending map[string]historicalLaunchAgent, complete bool) {
	if len(pending) == 0 || !complete {
		return
	}
	ctx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()
	checks := 0
	for index := range c.Locations {
		location := &c.Locations[index]
		proof, exists := pending[location.Path]
		if !exists || location.Shared || location.LaunchAgent.ConflictPath != "" {
			continue
		}
		if err := checkLaunchAgentFile(ctx, proof.configuration); err != nil {
			location.KeptBecause = "The service configuration or its folder could not be verified as private to this account."
			continue
		}
		if checks == 16 || ctx.Err() != nil {
			continue
		}
		checks++
		state := sys.LaunchAgentRegistration(ctx, c.absent.env, proof.label)
		location.LaunchAgent.Registration = string(state)
		switch state {
		case sys.LaunchAgentRegistered:
			location.KeptBecause = "A service with this label is still registered. This configuration stays kept."
		case sys.LaunchAgentNotRegistered:
			if checkLaunchAgentFile(ctx, proof.configuration) == nil && c.absent.CheckLocation(ctx) == nil {
				if c.historicalLaunchAgents == nil {
					c.historicalLaunchAgents = make(map[string]historicalLaunchAgent)
				}
				c.historicalLaunchAgents[location.Path] = proof
				location.Relation = "launch-agent-reference"
				location.Uncertain, location.KeptBecause = false, ""
			} else {
				location.LaunchAgent.Registration = string(sys.LaunchAgentUnknown)
			}
		}
	}
}
