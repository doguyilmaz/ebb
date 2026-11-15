//go:build !darwin || !cgo

package plist

import "context"

func nativeStringsFile(context.Context, string, []string) (map[string]string, bool, error) {
	return nil, false, nil
}

func nativeStringsBytes([]byte, []string) (map[string]string, bool, error) { return nil, false, nil }
