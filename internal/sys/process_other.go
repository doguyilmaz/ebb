//go:build !darwin || !cgo

package sys

import (
	"context"
	"errors"
)

func processExecutable(int) string { return "" }

func processAt(int) (ProcessIdentity, bool) { return ProcessIdentity{}, false }

func processes(context.Context) ([]ProcessIdentity, error) {
	return nil, errors.New("native running application inspection is unavailable on this platform")
}
