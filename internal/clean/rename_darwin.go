package clean

import "golang.org/x/sys/unix"

// The destination check and rename are one filesystem operation, so a newly
// created destination can never be replaced between a check and the move.
func renameNoReplace(from, to string) error {
	return renameNoReplaceAt(unix.AT_FDCWD, from, to)
}

func renameNoReplaceAt(dir int, from, to string) error {
	return renameNoReplaceBetween(dir, from, dir, to)
}

func renameNoReplaceBetween(fromDir int, from string, toDir int, to string) error {
	return unix.RenameatxNp(fromDir, from, toDir, to, unix.RENAME_EXCL)
}
