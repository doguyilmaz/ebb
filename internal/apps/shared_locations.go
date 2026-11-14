package apps

import (
	"path/filepath"
	"slices"
)

// Relationship matches do not establish exclusive ownership. Besides exact
// collisions, keep a parent claimed by one app and its child claimed by another.
// Walking path ancestors bounds this work by path depth, not all pairs of apps.
func markSharedLocations(apps []App) {
	owners := map[string][]int{}
	shared := map[string]bool{}
	for i, app := range apps {
		for _, path := range app.SharedPaths {
			shared[path] = true
		}
		for _, target := range app.Leftovers {
			owners[target.Path] = append(owners[target.Path], i)
			if filepath.Base(filepath.Dir(target.Path)) == "Group Containers" {
				shared[target.Path] = true
			}
		}
	}
	for path, claims := range owners {
		if len(claims) > 1 {
			shared[path] = true
		}
		for parent := filepath.Dir(path); parent != "."; parent = filepath.Dir(parent) {
			if other := owners[parent]; len(other) > 0 && (len(claims) > 1 || len(other) > 1 || claims[0] != other[0]) {
				shared[path], shared[parent] = true, true
			}
			if parent == filepath.Dir(parent) {
				break
			}
		}
	}
	for i := range apps {
		for _, target := range apps[i].Leftovers {
			if shared[target.Path] && !slices.Contains(apps[i].SharedPaths, target.Path) {
				apps[i].SharedPaths = append(apps[i].SharedPaths, target.Path)
			}
		}
	}
}
