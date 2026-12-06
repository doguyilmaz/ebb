package apps

import "strings"

type presenceObject struct{ device, inode uint64 }

type presenceIndex struct {
	byPath   map[string]int
	byObject map[presenceObject]int
	byID     map[string]int
	parents  map[string]fileIdentity
}

func indexPresence(current Catalogue) presenceIndex {
	index := presenceIndex{byPath: make(map[string]int, len(current.Bundles)), byObject: make(map[presenceObject]int, len(current.Bundles)), byID: make(map[string]int, len(current.Bundles)), parents: make(map[string]fileIdentity, len(current.directories))}
	for position, app := range current.Bundles {
		index.byPath[app.Path] = position
		index.byObject[presenceObject{app.stamp.directory.device, app.stamp.directory.inode}] = position
		// Only an example of another copy is needed to suppress disappearance.
		if _, exists := index.byID[strings.ToLower(app.BundleID)]; !exists {
			index.byID[strings.ToLower(app.BundleID)] = position
		}
	}
	for _, parent := range current.directories {
		index.parents[parent.path] = presenceParentIdentity(parent.stamp)
	}
	return index
}
