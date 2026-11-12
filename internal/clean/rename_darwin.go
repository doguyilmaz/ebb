package clean

import "golang.org/x/sys/unix"

// The destination check and rename are one filesystem operation, so a newly
// created destination can never be replaced between a check and the move.
func renameNoReplace(from, to string) error {
	return unix.RenameatxNp(unix.AT_FDCWD, from, unix.AT_FDCWD, to, unix.RENAME_EXCL)
}
