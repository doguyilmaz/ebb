package volume

import (
	"sync"
	"syscall"
)

const (
	mntReadOnly   = 0x1
	mntLocal      = 0x1000
	mntDontBrowse = 0x100000
)

// One statfs record contains two large fixed-size name arrays. Reuse the
// kernel buffer across location checks without caching the mount table itself.
var mountBuffers sync.Pool

func mounts() []mount {
	n, err := syscall.Getfsstat(nil, 2) // MNT_NOWAIT
	if err != nil || n == 0 {
		return nil
	}
	slot, _ := mountBuffers.Get().(*[]syscall.Statfs_t)
	if slot == nil {
		slot = new([]syscall.Statfs_t)
	}
	if cap(*slot) < n {
		*slot = make([]syscall.Statfs_t, n)
	}
	buf := (*slot)[:n]
	if cap(buf) <= 256 {
		defer mountBuffers.Put(slot)
	}
	if n, err = syscall.Getfsstat(buf, 2); err != nil {
		return nil
	}
	var out []mount
	for _, st := range buf[:min(n, len(buf))] {
		bs := uint64(st.Bsize)
		var items uint64
		if st.Files > st.Ffree && st.Files != ^uint64(0) {
			items = st.Files - st.Ffree
		}
		out = append(out, mount{items: items, on: cstr(st.Mntonname[:]), fs: cstr(st.Fstypename[:]), capacity: st.Blocks * bs, free: st.Bavail * bs, id: st.Fsid.Val,
			rdonly: st.Flags&mntReadOnly != 0, local: st.Flags&mntLocal != 0, hide: st.Flags&mntDontBrowse != 0})
	}
	return out
}

func cstr(b []int8) string {
	length := 0
	for length < len(b) && b[length] != 0 {
		length++
	}
	name := make([]byte, length)
	for i, c := range b[:length] {
		name[i] = byte(c)
	}
	return string(name)
}
