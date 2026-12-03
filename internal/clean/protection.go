package clean

import (
	"path/filepath"
	"strings"

	"github.com/bmatcuk/doublestar/v4"
)

type ProtectionMatch struct {
	Pattern  string
	Contains bool   // removing the path would also remove a protected location
	Child    string // a relative path actually observed while checking this folder
}

// ProtectionRules prepares the name check shared by cleanup and read-only
// browsing. Browsing does not inspect live filesystem identity.
type ProtectionRules []protectionPattern

type protectionPattern struct {
	original, normalized, base string
	literal, legacyBackslash   bool
	immediateChildrenOnly      bool
}

func NewProtectionRules(home string, patterns []string) ProtectionRules {
	rules := make(ProtectionRules, len(patterns))
	for i, pattern := range patterns {
		rules[i] = newProtectionPattern(home, pattern)
	}
	return rules
}

func newProtectionPattern(home, pattern string) protectionPattern {
	name := pattern
	if rest, ok := strings.CutPrefix(pattern, "~/"); ok {
		name = filepath.Join(home, rest)
	}
	name = normalizedGuardPath(name)
	base, literal := staticBase(name)
	return protectionPattern{original: pattern, normalized: name, base: base, literal: literal,
		immediateChildrenOnly: !literal && filepath.Dir(name) == base && !strings.Contains(name, "**") && !strings.ContainsAny(name, "{}"),
		legacyBackslash:       literal && name != base && name != "" && !strings.ContainsAny(name, "*?[{")}
}

func (r ProtectionRules) Match(path string) ProtectionMatch {
	if len(r) == 0 {
		return ProtectionMatch{}
	}
	return r.matchNormalized(normalizedGuardPath(path))
}

func (r ProtectionRules) matchNormalized(path string) ProtectionMatch {
	for _, rule := range r {
		if match := rule.match(path); match.Pattern != "" {
			return match
		}
	}
	return ProtectionMatch{}
}

func (r protectionPattern) match(path string) ProtectionMatch {
	if r.literal && within(path, r.base) || r.legacyBackslash && (within(path, r.normalized) || within(r.normalized, path)) {
		return ProtectionMatch{Pattern: r.original}
	}
	if matched, _ := doublestar.Match(r.normalized, path); matched {
		return ProtectionMatch{Pattern: r.original}
	}
	if r.base != "/" && within(r.base, path) {
		return ProtectionMatch{Pattern: r.original, Contains: true}
	}
	return ProtectionMatch{}
}
