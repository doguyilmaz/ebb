//go:build darwin && cgo

package apps

/*
#cgo CFLAGS: -fobjc-arc
#cgo LDFLAGS: -framework Foundation -framework Security
#include <stdlib.h>
char *ebb_app_signature(const char *path);
*/
import "C"

import (
	"encoding/json"
	"unsafe"
)

func nativeAppSignature(path string) AppSignature {
	name := C.CString(path)
	defer C.free(unsafe.Pointer(name))
	output := C.ebb_app_signature(name)
	if output == nil {
		return AppSignature{State: "unavailable", Groups: []string{}}
	}
	defer C.free(unsafe.Pointer(output))
	var result AppSignature
	if err := json.Unmarshal([]byte(C.GoString(output)), &result); err != nil {
		return AppSignature{State: "unavailable", Groups: []string{}}
	}
	return result
}
