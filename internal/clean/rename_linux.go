package clean

import "golang.org/x/sys/unix"

func renameNoReplace(from, to string) error {
	return renameNoReplaceAt(unix.AT_FDCWD, from, to)
}

func renameNoReplaceAt(dir int, from, to string) error {
	return renameNoReplaceBetween(dir, from, dir, to)
}

func renameNoReplaceBetween(fromDir int, from string, toDir int, to string) error {
	return unix.Renameat2(fromDir, from, toDir, to, unix.RENAME_NOREPLACE)
}
