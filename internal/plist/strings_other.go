//go:build !darwin || !cgo

package plist

import (
	"context"
	"errors"
)

func nativeStringsFile(context.Context, string, []string) (map[string]string, bool, error) {
	return nil, false, nil
}

func nativeStringsBytes([]byte, []string) (map[string]string, bool, error) { return nil, false, nil }

func nativeBinaryLaunchAgent([]byte) (map[string]string, error) {
	return nil, errors.New("binary property list reader is unavailable")
}
