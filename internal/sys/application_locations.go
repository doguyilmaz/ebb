package sys

import (
	"context"
	"errors"
	"path/filepath"
	"strings"
	"unicode"
	"unicode/utf8"
)

// KnownApplicationLocations queries registered apps and the local Spotlight
// index. An empty result is not an exhaustive uninstallation/whole-disk proof.
// Paths are metadata results only; callers must verify current filesystem state.
func KnownApplicationLocations(ctx context.Context, env Env, identifier string) ([]string, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if !validApplicationLookupIdentifier(identifier) {
		return nil, errors.New("application identifier cannot be queried safely")
	}
	provider, ok := env.(interface {
		ApplicationLocations(context.Context, string) ([]string, error)
	})
	if !ok {
		return nil, errors.New("registered/indexed application locations are unavailable")
	}
	paths, err := provider.ApplicationLocations(ctx, identifier)
	if ctx.Err() != nil {
		return nil, ctx.Err()
	}
	if err != nil {
		return nil, err
	}
	if len(paths) > 256 {
		return nil, errors.New("known application locations exceed their limit")
	}
	bytes := 0
	for _, path := range paths {
		bytes += len(path)
		if !filepath.IsAbs(path) || filepath.Clean(path) != path || len(path) > 4096 || bytes > 1<<20 || !utf8.ValidString(path) || strings.ContainsRune(path, 0) {
			return nil, errors.New("known application locations contain an unsupported path")
		}
	}
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	return paths, nil
}

func validApplicationLookupIdentifier(identifier string) bool {
	return len(identifier) >= 3 && len(identifier) <= 255 && strings.Contains(identifier, ".") && !strings.ContainsFunc(identifier, func(r rune) bool {
		return !(r >= 'a' && r <= 'z' || r >= 'A' && r <= 'Z' || r >= '0' && r <= '9' || r == '.' || r == '-' || r == '_')
	})
}

func (real) ApplicationLocations(ctx context.Context, identifier string) ([]string, error) {
	return applicationLocations(ctx, identifier)
}
func (o overlay) ApplicationLocations(ctx context.Context, identifier string) ([]string, error) {
	return KnownApplicationLocations(ctx, o.Env, identifier)
}
func (f *Fake) ApplicationLocations(ctx context.Context, identifier string) ([]string, error) {
	if f.ApplicationLocationsFn == nil {
		return nil, ErrSandbox
	}
	return f.ApplicationLocationsFn(ctx, identifier)
}

// ProcessApplicationIdentifier asks the OS for a running app's identity bound
// to the same kernel PID/start/UID observation. It never launches an app.
func ProcessApplicationIdentifier(ctx context.Context, env Env, process ProcessIdentity) (string, error) {
	if err := ctx.Err(); err != nil {
		return "", err
	}
	if process.PID <= 0 || process.PID > 1<<31-1 || process.Started == 0 {
		return "", errors.New("running app has no verified process identity")
	}
	provider, ok := env.(interface {
		RunningApplicationIdentifier(context.Context, ProcessIdentity) (string, error)
	})
	if !ok {
		return "", errors.New("running app identity is unavailable")
	}
	id, err := provider.RunningApplicationIdentifier(ctx, process)
	if ctx.Err() != nil {
		return "", ctx.Err()
	}
	if err != nil {
		return "", err
	}
	if len(id) == 0 || len(id) > 255 || !utf8.ValidString(id) || strings.ContainsAny(id, "/\\\x00") || strings.ContainsFunc(id, func(r rune) bool { return unicode.IsControl(r) || unicode.IsSpace(r) }) {
		return "", errors.New("running app identity is unavailable")
	}
	if err := ctx.Err(); err != nil {
		return "", err
	}
	return id, nil
}

func (real) RunningApplicationIdentifier(ctx context.Context, process ProcessIdentity) (string, error) {
	return processApplicationIdentifier(ctx, process)
}
func (o overlay) RunningApplicationIdentifier(ctx context.Context, process ProcessIdentity) (string, error) {
	return ProcessApplicationIdentifier(ctx, o.Env, process)
}
func (f *Fake) RunningApplicationIdentifier(ctx context.Context, process ProcessIdentity) (string, error) {
	if f.ProcessApplicationIdentifierFn == nil {
		return "", ErrSandbox
	}
	return f.ProcessApplicationIdentifierFn(ctx, process)
}
