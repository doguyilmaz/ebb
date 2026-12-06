package apps

import (
	"context"
	"path/filepath"
	"strings"
	"time"

	"github.com/doguyilmaz/ebb/internal/walk"
)

type observedLaunchAgent struct {
	configuration walk.InspectionLocation
	digest        [32]byte
}

func observedLaunchAgentBytes(agents []observedLaunchAgent) uint64 {
	bytes := uint64(cap(agents) * 128)
	for _, agent := range agents {
		bytes += agent.configuration.RetainedBytes()
	}
	return bytes
}

// CaptureLaunchAgents is part of the opt-in presence read. A partial read
// drops this evidence while preserving the app catalogue observation.
func (history PresenceHistory) CaptureLaunchAgents(ctx context.Context, home, shared string) PresenceHistory {
	history.launchAgents = nil
	if !history.valid || len(history.baseline.bundles) == 0 {
		return history
	}
	ctx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()
	resolved, err := filepath.EvalSymlinks(home)
	if err != nil {
		return history
	}
	bundles := make(map[string]Bundle, len(history.baseline.bundles))
	identifierCounts := make(map[string]int, len(history.baseline.bundles))
	for _, bundle := range history.baseline.bundles {
		identifierCounts[strings.ToLower(bundle.BundleID)]++
		bundles[bundle.Path] = bundle
		bundles[bundle.stamp.resolved] = bundle
	}
	type match struct {
		bundle Bundle
		agent  launchAgentDefinition
	}
	labels := make(launchAgentLabels)
	matches := map[string]match{}
	userAgents := filepath.Join(resolved, "Library", "LaunchAgents")
	err = visitLaunchAgentDefinitions(ctx, userAgents, func(path string, definition launchAgentDefinition) error {
		labels.record(definition.reference.Label, path)
		program := definition.referencedProgram
		if program == "" || (definition.invocation.Program == "" && !definition.simpleSession) {
			return nil
		}
		for ancestor := filepath.Dir(program); ancestor != "/"; ancestor = filepath.Dir(ancestor) {
			bundle, found := bundles[ancestor]
			if !found {
				continue
			}
			if !bundle.Apple && !bundle.SystemProtected && identifierCounts[strings.ToLower(bundle.BundleID)] == 1 {
				matches[path] = match{bundle, definition}
			}
			break
		}
		return nil
	})
	if err != nil || len(matches) == 0 {
		return history
	}
	if shared != "" {
		err = visitLaunchAgentDefinitions(ctx, shared, func(path string, definition launchAgentDefinition) error {
			labels.record(definition.reference.Label, path)
			return nil
		})
		if err != nil {
			return history
		}
	}
	evidence := make(map[string][]observedLaunchAgent)
	for path, candidate := range matches {
		label, bundle := candidate.agent.reference.Label, candidate.bundle
		if !launchAgentLabelMatches(label, bundle.BundleID) || labels.other(label, path) != "" || bundle.Revalidate(ctx) != nil {
			continue
		}
		proof, reason := candidate.agent.verify(ctx, bundle, candidate.agent.referencedProgram)
		if reason == "" && bundle.Revalidate(ctx) == nil {
			evidence[bundle.Path] = append(evidence[bundle.Path], observedLaunchAgent{proof.configuration, proof.digest})
		}
	}
	if current, err := filepath.EvalSymlinks(home); err != nil || current != resolved || ctx.Err() != nil {
		return history
	}
	next := history
	next.launchAgents = evidence
	if next.RetainedBytes() > maxPresenceHistoryBytes {
		return history
	}
	return next
}

func (absent AbsentApplication) observedLaunchAgent(ctx context.Context, current launchAgentDefinition) bool {
	for _, observed := range absent.observation.launchAgents {
		if observed.configuration.ResolvedPath() == current.configuration.ResolvedPath() &&
			observed.configuration.SameObject(current.configuration) && observed.digest == current.digest &&
			observed.configuration.Revalidate(ctx) == nil {
			return true
		}
	}
	return false
}
