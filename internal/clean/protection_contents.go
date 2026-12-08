package clean

import (
	"context"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"syscall"

	"github.com/doguyilmaz/ebb/internal/walk"
)

// LocationProtection matches the displayed and physical spelling of a location
// with the same rules used when it reaches a cleanup review.
type LocationProtection struct {
	display, physical ProtectionRules
}

func NewLocationProtection(home string, patterns []string) LocationProtection {
	rules := NewProtectionRules(home, patterns)
	p := LocationProtection{display: rules}
	if len(rules) != 0 {
		if resolved, err := filepath.EvalSymlinks(home); err == nil && resolved != home {
			p.physical = NewProtectionRules(resolved, patterns)
		}
	}
	return p
}

func (p LocationProtection) physicalRules() ProtectionRules {
	if p.physical == nil {
		return p.display
	}
	return p.physical
}

func (p LocationProtection) Match(ctx context.Context, path, resolved string) (ProtectionMatch, error) {
	if match := p.display.Match(path); match.Pattern != "" {
		return match, nil
	}
	if path != resolved || p.physical != nil {
		if match := p.physicalRules().Match(resolved); match.Pattern != "" {
			return match, nil
		}
	}
	return p.matchContents(ctx, path, resolved, nil)
}

// A literal protected child already matches its ancestor by name. Only a
// wildcard whose fixed prefix encloses this location needs directory entries.
func (r ProtectionRules) mayMatchBelow(path string) bool {
	if len(r) == 0 {
		return false
	}
	path = normalizedGuardPath(path)
	for _, rule := range r {
		if !rule.literal && within(path, rule.base) && (path == rule.base || !rule.immediateChildrenOnly) {
			return true
		}
	}
	return false
}

func (p LocationProtection) checkContents(ctx context.Context, path, resolved string, info fs.FileInfo) error {
	match, err := p.matchContents(ctx, path, resolved, info)
	if err != nil {
		return fmt.Errorf("could not check the folder against your protect list: %w", err)
	}
	if match.Pattern != "" {
		return fmt.Errorf("contains %q, which matches your protect rule (%s)", match.Child, match.Pattern)
	}
	return ctx.Err()
}

func (p LocationProtection) matchContents(ctx context.Context, path, resolved string, info fs.FileInfo) (ProtectionMatch, error) {
	display := p.display.mayMatchBelow(path)
	physicalRules := p.physicalRules()
	physical := (path != resolved || p.physical != nil) && physicalRules.mayMatchBelow(resolved)
	if !display && !physical {
		return ProtectionMatch{}, nil
	}
	if info == nil {
		var err error
		info, err = os.Lstat(resolved)
		if err != nil {
			return ProtectionMatch{}, err
		}
	}
	if !info.IsDir() {
		return ProtectionMatch{}, nil
	}
	stat, ok := info.Sys().(*syscall.Stat_t)
	if !ok {
		return ProtectionMatch{}, syscall.ESTALE
	}
	var match ProtectionMatch
	err := walk.VisitCleanupNames(ctx, resolved, uint64(stat.Dev), stat.Ino, func(relative string) error {
		if display {
			match = p.display.Match(filepath.Join(path, relative))
		}
		if match.Pattern == "" && physical {
			match = physicalRules.Match(filepath.Join(resolved, relative))
		}
		if match.Pattern == "" {
			return nil
		}
		match.Contains = true
		match.Child = relative
		return fs.SkipAll
	})
	if match.Pattern != "" && (err == nil || errors.Is(err, fs.SkipAll)) {
		return match, nil
	}
	return ProtectionMatch{}, err
}
