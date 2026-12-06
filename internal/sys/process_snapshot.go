package sys

import (
	"context"
	"errors"
)

// Processes reads the current account's executable identities, never arguments
// or environment. This does not inspect another account's protected processes. The
// optional provider keeps host processes out of fake/sandbox test sessions.
func Processes(ctx context.Context, env Env) ([]ProcessIdentity, error) {
	if provider, ok := env.(interface {
		Processes(context.Context) ([]ProcessIdentity, error)
	}); ok {
		return provider.Processes(ctx)
	}
	return nil, errors.New("running application identities are unavailable")
}

func (real) Processes(ctx context.Context) ([]ProcessIdentity, error) { return processes(ctx) }
func (o overlay) Processes(ctx context.Context) ([]ProcessIdentity, error) {
	return Processes(ctx, o.Env)
}

func (f *Fake) Processes(ctx context.Context) ([]ProcessIdentity, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if f.ProcessesFn != nil {
		return f.ProcessesFn(ctx)
	}
	return nil, nil
}
