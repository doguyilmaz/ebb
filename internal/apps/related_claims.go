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
	app        RelatedApplicationMatch
}

// RelatedApplicationMatch records one catalogue match that kept this location.
// A match is evidence of possible shared use, not proof of ownership.
type RelatedApplicationMatch struct {
	Name     string `json:"name"`
	Path     string `json:"path"`
	BundleID string `json:"bundleId"`
	Kind     string `json:"kind"`
}

func applicationMatch(bundle Bundle, kind string) *RelatedApplicationMatch {
	return &RelatedApplicationMatch{Name: bundle.Name, Path: bundle.Path, BundleID: bundle.BundleID, Kind: kind}
}

func (claim relatedClaim) match(kind string) *RelatedApplicationMatch {
	match := claim.app
	match.Kind = kind
	return &match
}

func (match *RelatedApplicationMatch) textBytes() int {
	if match == nil {
		return 0
	}
	return len(match.Name) + len(match.Path) + len(match.BundleID) + len(match.Kind)
}

func sameBundleDirectory(a, b Bundle) bool {
	return a.stamp.directory.device == b.stamp.directory.device && a.stamp.directory.inode == b.stamp.directory.inode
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
		if sameBundleDirectory(bundle, selected) {
			continue
		}
		claim := relatedClaim{id: strings.ToLower(bundle.BundleID), names: relatedNames(bundle), sameBundle: strings.EqualFold(bundle.BundleID, selected.BundleID), app: *applicationMatch(bundle, "")}
		for _, known := range knownLocations(bundle.BundleID) {
			claim.known = append(claim.known, strings.ToLower(filepath.Join(home, known.path)))
		}
		claims = append(claims, claim)
	}
	return claims
}

func claimedByAnother(ctx context.Context, home, path string, claims []relatedClaim) (*RelatedApplicationMatch, error) {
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
				return nil, err
			}
		}
		if claim.sameBundle {
			return claim.match("same-identifier"), nil
		}
		if matches != nil && matches(entry, claim.id, claim.names) {
			return claim.match("location-rule"), nil
		}
		for _, known := range claim.known {
			if relatedWithin(folded, known) || relatedWithin(known, folded) {
				return claim.match("documented-overlap"), nil
			}
		}
	}
	return nil, ctx.Err()
}

func relatedWithin(path, parent string) bool {
	return path == parent || strings.HasPrefix(path, parent+string(filepath.Separator))
}
