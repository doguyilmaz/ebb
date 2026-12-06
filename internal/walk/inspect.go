package walk

import (
	"context"
	"errors"
	"time"
)

// Inspect reads selected files/subtrees using the normal native readers. Its
// partial ancestors are navigation/evidence only: they cannot authorize removal,
// be incrementally expanded or be saved as a complete disk snapshot.
func Inspect(ctx context.Context, opt Options, paths []string, every time.Duration, fn func(Progress)) (*Result, error) {
	if len(paths) == 0 {
		return nil, errors.New("inspection needs selected paths")
	}
	s, err := start(ctx, opt, paths)
	if err != nil {
		return nil, err
	}
	return s.follow(every, fn)
}
