package volume

import (
	"strings"
	"syscall"
)

func statfsReadOnly(st *syscall.Statfs_t) bool { return st.Flags&mntReadOnly != 0 }

func fromStatfs(st *syscall.Statfs_t) Breakdown {
	bs := uint64(st.Bsize)
	total := st.Blocks * bs
	return Breakdown{Capacity: total, Free: st.Bavail * bs, Used: total - st.Bavail*bs, DataUsed: (st.Blocks - st.Bfree) * bs}
}

func device(st *syscall.Statfs_t) string {
	return strings.TrimPrefix(cstr(st.Mntfromname[:]), "/dev/")
}

func apfsContainer(st *syscall.Statfs_t) string {
	if cstr(st.Fstypename[:]) != "apfs" {
		return ""
	}
	return containerHint(device(st))
}
