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
