//go:build darwin && cgo

package apps

/*
#cgo CFLAGS: -fobjc-arc
#cgo LDFLAGS: -framework Foundation
#include <stdlib.h>
int ebb_app_deletable(const char *path);
*/
import "C"
import (
	"os"
	"unsafe"
)

// CanTrashBundle checks actual delete permissions, rather than assuming that
// root ownership alone requires elevation. The planner checks again at review.
func CanTrashBundle(path string) bool {
	info, err := os.Lstat(path)
	if err != nil || !info.IsDir() {
		return false
	}
	p := C.CString(path)
	defer C.free(unsafe.Pointer(p))
	return C.ebb_app_deletable(p) != 0
}
