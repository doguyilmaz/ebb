//go:build !darwin || !cgo

package sys

import (
	"context"
	"errors"
)

func applicationLocations(context.Context, string) ([]string, error) {
	return nil, errors.New("native application presence lookup is unavailable")
}

func processApplicationIdentifier(context.Context, ProcessIdentity) (string, error) {
	return "", errors.New("native running application identity is unavailable")
}
