package apps

import "context"

func (c *RelatedCandidates) readSystemLaunchDaemons(ctx context.Context, retained *int) error {
	return visitLaunchAgentDefinitions(ctx, c.systemLaunchDaemons, func(path string, definition launchAgentDefinition) error {
		program := definition.referencedProgram
		if _, inside := relatedProgramPath(c.bundle, program); !inside {
			return nil
		}
		reference := *definition.reference
		cost := len(path) + len(reference.Label) + len(program)
		if len(c.Locations) >= 512 || *retained+cost > 1<<20 {
			return errRelatedBudget
		}
		// System registrations live in a different launchd domain. These
		// configurations supply display evidence, not user-agent conflicts
		// or private removal proofs.
		reference.Scope = "system"
		reference.Target, reference.TargetKind = program, "program"
		if c.absent != nil {
			reference.Match = "earlier-path"
		}
		c.Locations = append(c.Locations, RelatedLocation{
			Path: path, Relation: "launch-daemon-reference", Shared: true, Uncertain: true, LaunchAgent: &reference,
			KeptBecause: "This plist configures a system service. It stays outside app removal.",
		})
		*retained += cost
		return nil
	})
}
