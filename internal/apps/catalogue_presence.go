package apps

import (
	"context"
	"crypto/sha256"
	"errors"
	"path/filepath"
	"slices"
	"strings"
)

// catalogueDirectory records an enumerated parent. Its timestamps naturally
// change when an app leaves; its object identity must remain the same.
type catalogueDirectory struct {
	path  string
	stamp fileIdentity
}

// PresenceObservation is an owned, in-memory metadata snapshot. It cannot be
// reconstructed from JSON and grants no inspection, ownership or removal proof.
// The caller owns its lifetime; persistence/background observation are separate.
type PresenceObservation struct {
	bundles     []Bundle
	directories []catalogueDirectory
	source      CatalogueSource
	valid       bool
}

type PresenceChange struct {
	Before Bundle  `json:"before"`
	After  *Bundle `json:"after,omitempty"`
	Kind   string  `json:"kind"` // updated | replaced | moved | other-copy | missing | unavailable
	Reason string  `json:"reason,omitempty"`
}

// ObservePresence captures an already completed owned read without more I/O.
// Both arrays and recipe are copied, so later caller mutations cannot rewrite
// history. Existing catalogue entry/metadata/folder budgets also bound this copy.
func (c Catalogue) ObservePresence() (PresenceObservation, error) {
	if !c.Proof().Complete() {
		return PresenceObservation{}, errors.New("application presence needs a complete owned catalogue")
	}
	return PresenceObservation{bundles: slices.Clone(c.Bundles), directories: slices.Clone(c.directories), source: CatalogueSource{Directories: slices.Clone(c.source.Directories), AdditionalBundles: slices.Clone(c.source.AdditionalBundles)}, valid: true}, nil
}

// Compare classifies two observations of the same requested locations. Missing
// means absent from those locations, never uninstalled from the whole Mac. A
// missing/replaced parent, partial read or changed recipe cannot establish it.
// This is deliberately not a current-filesystem revalidation or cleanup proof.
func (before PresenceObservation) Compare(ctx context.Context, current Catalogue) ([]PresenceChange, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if !before.valid || !current.Proof().Complete() {
		return nil, errors.New("application presence comparison needs two complete owned observations")
	}
	if !slices.Equal(before.source.Directories, current.source.Directories) || !slices.Equal(before.source.AdditionalBundles, current.source.AdditionalBundles) {
		return nil, errors.New("application presence locations changed; start a new observation")
	}
	type object struct{ device, inode uint64 }
	byPath := make(map[string]int, len(current.Bundles))
	byObject := make(map[object]int, len(current.Bundles))
	byID := make(map[string]int, len(current.Bundles))
	for index, app := range current.Bundles {
		byPath[app.Path] = index
		byObject[object{app.stamp.directory.device, app.stamp.directory.inode}] = index
		// Catalogue order is deterministic; only an example of an existing copy
		// is needed to suppress a disappearance, never an exhaustive copy list.
		if _, exists := byID[strings.ToLower(app.BundleID)]; !exists {
			byID[strings.ToLower(app.BundleID)] = index
		}
	}
	parents := make(map[string]fileIdentity, len(current.directories))
	for _, parent := range current.directories {
		parents[parent.path] = presenceParentIdentity(parent.stamp)
	}
	previousParents := make(map[string]fileIdentity, len(before.directories))
	for _, parent := range before.directories {
		previousParents[parent.path] = presenceParentIdentity(parent.stamp)
	}
	changes := []PresenceChange{}
	for index, app := range before.bundles {
		if index%64 == 0 {
			if err := ctx.Err(); err != nil {
				return nil, err
			}
		}
		change := PresenceChange{Before: app}
		if position, ok := byPath[app.Path]; ok {
			next := current.Bundles[position]
			if next == app {
				continue
			}
			change.After = &next
			if next.stamp.directory.device == app.stamp.directory.device && next.stamp.directory.inode == app.stamp.directory.inode {
				change.Kind = "updated"
			} else {
				change.Kind = "replaced"
			}
		} else if position, ok := byObject[object{app.stamp.directory.device, app.stamp.directory.inode}]; ok {
			next := current.Bundles[position]
			change.Kind, change.After = "moved", &next
		} else if position, ok := byID[strings.ToLower(app.BundleID)]; ok {
			next := current.Bundles[position]
			change.Kind, change.After = "other-copy", &next
		} else {
			parent := filepath.Dir(app.Path)
			old, observedBefore := previousParents[parent]
			latest, observedNow := parents[parent]
			if current.nonBundles[sha256.Sum256([]byte(strings.ToLower(app.Path)))] {
				change.Kind = "unavailable"
				change.Reason = "An app-shaped file or link occupies this location."
			} else if observedBefore && observedNow && old == latest {
				change.Kind = "missing"
				change.Reason = "Not in the checked locations; it may have moved elsewhere."
			} else {
				change.Kind = "unavailable"
				change.Reason = "The app's earlier parent could not be checked as the same folder."
			}
		}
		changes = append(changes, change)
	}
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	return changes, nil
}

func presenceParentIdentity(value fileIdentity) fileIdentity {
	value.size, value.modified, value.changed, value.links = 0, 0, 0, 0
	return value
}
