package apps

import (
	"context"
	"path/filepath"
	"slices"
	"strings"
)

type relatedClaim struct {
	id         string
	names      []string
	known      []string
	sameBundle bool
}

func relatedNames(bundle Bundle) []string {
	var names []string
	for _, name := range []string{bundle.Name, strings.TrimSuffix(filepath.Base(bundle.Path), filepath.Ext(bundle.Path))} {
		name = strings.ToLower(name)
		if len(name) >= 3 && !slices.Contains(names, name) {
			names = append(names, name)
		}
	}
	return names
}

func compileRelatedClaims(home string, selected Bundle, bundles []Bundle) []relatedClaim {
	claims := make([]relatedClaim, 0, len(bundles))
	for _, bundle := range bundles {
		if bundle.stamp.directory.device == selected.stamp.directory.device && bundle.stamp.directory.inode == selected.stamp.directory.inode {
			continue
		}
		claim := relatedClaim{id: strings.ToLower(bundle.BundleID), names: relatedNames(bundle), sameBundle: strings.EqualFold(bundle.BundleID, selected.BundleID)}
		for _, known := range knownLocations(bundle.BundleID) {
			claim.known = append(claim.known, strings.ToLower(filepath.Join(home, known.path)))
		}
		claims = append(claims, claim)
	}
	return claims
}

func claimedByAnother(ctx context.Context, home, path string, claims []relatedClaim) (bool, error) {
	folded := strings.ToLower(path)
	var matchingPlace *place
	var entry string
	longestPrefix := 0
	for i := range places {
		prefix := strings.ToLower(filepath.Join(home, "Library", places[i].dir)) + string(filepath.Separator)
		if rest, ok := strings.CutPrefix(folded, prefix); ok && len(prefix) > longestPrefix {
			matchingPlace = &places[i]
			entry, _, _ = strings.Cut(rest, string(filepath.Separator))
			longestPrefix = len(prefix)
		}
	}
	var matches func(string, string, []string) bool
	if matchingPlace != nil {
		matches = matchingPlace.match
		if matchingPlace.dir == byHostPreferences {
			// The candidate's domain is invariant across catalogue claims.
			// Do not parse and validate the same host suffix once per app.
			domain, _, ok := byHostDomain(entry)
			if ok {
				entry, matches = domain, byID
			} else {
				matches = nil
			}
		}
	}
	for i, claim := range claims {
		if i%64 == 0 {
			if err := ctx.Err(); err != nil {
				return false, err
			}
		}
		if claim.sameBundle {
			return true, nil
		}
		if matches != nil && matches(entry, claim.id, claim.names) {
			return true, nil
		}
		for _, known := range claim.known {
			if relatedWithin(folded, known) || relatedWithin(known, folded) {
				return true, nil
			}
		}
	}
	return false, ctx.Err()
}

func relatedWithin(path, parent string) bool {
	return path == parent || strings.HasPrefix(path, parent+string(filepath.Separator))
}
