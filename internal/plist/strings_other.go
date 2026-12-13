//go:build !darwin || !cgo

package plist

import (
	"context"
	"errors"
)

func nativeDictionaryJSON([]byte) []byte { return nil }

func nativeStringsFile(context.Context, string, []string) (map[string]string, bool, error) {
	return nil, false, nil
}

func nativeStringsBytes([]byte, []string) (map[string]string, bool, error) { return nil, false, nil }

func nativeBinaryLaunchAgent([]byte) (map[string]string, bool, uint64, error) {
	return nil, false, 0, errors.New("binary property list reader is unavailable")
}
