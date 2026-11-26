//go:build !darwin && !linux

package clean

import "errors"

func renameNoReplace(from, to string) error {
	return errors.New("automatic Trash moves are unavailable on this platform; use the system file manager")
}

func renameNoReplaceAt(_ int, _, _ string) error {
	return errors.New("permanent cleanup is unavailable on this platform; use the system file manager")
}
