//go:build !darwin

package fsevents

import (
	"context"
	"errors"
	"time"
)

// ErrUnsupported: without FSEvents every scan is complete.
var ErrUnsupported = errors.New("fsevents: not available on this system")

func Current() uint64    { return 0 }
func UUID(string) string { return "" }

func Watch(context.Context, string, uint64, time.Duration, func([]Event), <-chan FlushRequest) error {
	return ErrUnsupported
}

func WatchWithFence(context.Context, string, uint64, time.Duration, func([]Event), <-chan FlushRequest, string) error {
	return ErrUnsupported
}
