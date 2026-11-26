package clean

import "golang.org/x/sys/unix"

func renameNoReplace(from, to string) error {
	return renameNoReplaceAt(unix.AT_FDCWD, from, to)
}

func renameNoReplaceAt(dir int, from, to string) error {
	return unix.Renameat2(dir, from, dir, to, unix.RENAME_NOREPLACE)
}
