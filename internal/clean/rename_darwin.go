package clean

import "golang.org/x/sys/unix"

// The destination check and rename are one filesystem operation, so a newly
// created destination can never be replaced between a check and the move.
func renameNoReplace(from, to string) error {
	return renameNoReplaceAt(unix.AT_FDCWD, from, to)
}

func renameNoReplaceAt(dir int, from, to string) error {
	return unix.RenameatxNp(dir, from, dir, to, unix.RENAME_EXCL)
}
