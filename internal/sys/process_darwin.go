//go:build darwin && cgo

package sys

/*
#include <libproc.h>
*/
import "C"

import (
	"bytes"
	"unsafe"
)

// libproc avoids launching ps for the native helper's frequent status reads.
func processExecutable(pid int) string {
	if pid <= 0 || pid > 1<<31-1 {
		return ""
	}
	var path [C.PROC_PIDPATHINFO_MAXSIZE]byte
	n := C.proc_pidpath(C.int(pid), unsafe.Pointer(&path[0]), C.uint32_t(len(path)))
	if n <= 0 || int(n) > len(path) {
		return ""
	}
	return string(bytes.TrimRight(path[:n], "\x00"))
}

func processAt(pid int) (ProcessIdentity, bool) {
	var info C.struct_proc_bsdinfo
	n := C.proc_pidinfo(C.int(pid), C.PROC_PIDTBSDINFO, 0, unsafe.Pointer(&info), C.int(unsafe.Sizeof(info)))
	if n != C.int(unsafe.Sizeof(info)) {
		return ProcessIdentity{}, false
	}
	path := processExecutable(pid)
	var after C.struct_proc_bsdinfo
	n = C.proc_pidinfo(C.int(pid), C.PROC_PIDTBSDINFO, 0, unsafe.Pointer(&after), C.int(unsafe.Sizeof(after)))
	if path == "" || n != C.int(unsafe.Sizeof(after)) || info.pbi_start_tvsec != after.pbi_start_tvsec || info.pbi_start_tvusec != after.pbi_start_tvusec || info.pbi_uid != after.pbi_uid {
		return ProcessIdentity{}, false
	}
	return ProcessIdentity{PID: pid, Executable: path, Started: uint64(info.pbi_start_tvsec)*1_000_000 + uint64(info.pbi_start_tvusec), UID: uint32(info.pbi_uid)}, true
}
