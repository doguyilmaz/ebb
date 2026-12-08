package dupes

import (
	"fmt"
	"os"
	"syscall"
)

// FileStamp binds a content read to the regular file that supplied it. It is
// saved by the engine, never accepted as proof from a cleanup caller.
type FileStamp struct {
	Dev      int64  `json:"dev"`
	Ino      uint64 `json:"ino"`
	Size     int64  `json:"size"`
	Modified int64  `json:"modified"`
	Changed  int64  `json:"changed"`
	Mode     uint32 `json:"mode"`
	Links    uint64 `json:"links"`
}

func stamp(fi os.FileInfo) (FileStamp, bool) {
	if fi == nil {
		return FileStamp{}, false
	}
	st, ok := fi.Sys().(*syscall.Stat_t)
	if !ok || !fi.Mode().IsRegular() || fi.Size() < 0 {
		return FileStamp{}, false
	}
	return FileStamp{Dev: int64(st.Dev), Ino: st.Ino, Size: fi.Size(), Modified: fi.ModTime().UnixNano(),
		Changed: changeTime(st), Mode: uint32(fi.Mode()), Links: uint64(st.Nlink)}, true
}

// StampOf captures metadata already read by a caller; it performs no I/O.
func StampOf(fi os.FileInfo) (FileStamp, bool) { return stamp(fi) }

func (s FileStamp) Verifiable() bool {
	return s.Ino != 0 && s.Changed != 0 && s.Size >= 0 && s.Links > 0
}

func (s FileStamp) Matches(fi os.FileInfo) bool {
	current, ok := stamp(fi)
	return ok && current == s
}

func (s FileStamp) Check(path string) error {
	fi, err := os.Lstat(path)
	if err != nil {
		return err
	}
	if !s.Matches(fi) {
		return fmt.Errorf("file changed since its content was checked: %s", path)
	}
	return nil
}
