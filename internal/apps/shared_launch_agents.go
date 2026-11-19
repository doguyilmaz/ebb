package apps

import (
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
)

// The engine chooses this source independently of API requests. It contributes
// conflict evidence and kept rows but never a private removal proof.
func (c *RelatedCandidates) readSharedLaunchAgents(ctx context.Context, labels launchAgentLabels, retained *int) error {
	return visitLaunchAgentDefinitions(ctx, c.sharedLaunchAgents, func(path string, definition launchAgentDefinition) error {
		reference := definition.reference
		labels.record(reference.Label, path)
		if _, inside := relatedProgramPath(c.bundle, definition.referencedProgram); !inside {
			return nil
		}
		cost := len(path) + len(reference.Label) + len(reference.Target)
		if len(c.Locations) == 512 || *retained+cost > 1<<20 {
			return errRelatedBudget
		}
		reference.Scope = "shared"
		if c.absent != nil {
			reference.Match = "earlier-path"
		}
		c.Locations = append(c.Locations, RelatedLocation{Path: path, Relation: "launch-agent-reference", Shared: true, Uncertain: true,
			KeptBecause: "This LaunchAgent is configured for all users. Its plist stays kept.", LaunchAgent: reference})
		*retained += cost
		return nil
	})
}

func visitLaunchAgentDefinitions(ctx context.Context, directory string, visit func(string, launchAgentDefinition) error) error {
	folder, proof, err := openRelatedObject(ctx, directory, true)
	if errors.Is(err, os.ErrNotExist) {
		// The standard directory can be absent. A missing or linked ancestor
		// cannot establish that it is safely absent.
		parent, _, err := openRelatedObject(ctx, filepath.Dir(directory), true)
		if err == nil {
			parent.Close()
		}
		return err
	}
	if err != nil {
		return err
	}
	defer folder.Close()
	entries, files, bytes := 2048, 256, int64(1<<20)
	var incomplete error
	for {
		if err := ctx.Err(); err != nil {
			return err
		}
		batch, readErr := folder.ReadDir(64)
		for _, entry := range batch {
			entries--
			if entries < 0 {
				return errRelatedBudget
			}
			if entry.IsDir() || !strings.EqualFold(filepath.Ext(entry.Name()), ".plist") {
				continue
			}
			files--
			if files < 0 {
				return errRelatedBudget
			}
			path := filepath.Join(directory, entry.Name())
			definition, err := readLaunchAgent(ctx, path, &bytes)
			switch {
			case errors.Is(err, errRelatedBudget):
				return err
			case errors.Is(err, errInvalidLaunchAgent):
				continue
			case err != nil:
				incomplete = err
				continue
			}
			if definition.uncertainLabels {
				incomplete = errors.New("a binary LaunchAgent contains an ambiguous dictionary")
			}
			if definition.reference != nil {
				if err := visit(path, definition); err != nil {
					return err
				}
			}
		}
		if errors.Is(readErr, io.EOF) {
			return errors.Join(incomplete, proof.Revalidate(ctx))
		}
		if readErr != nil {
			return readErr
		}
	}
}
