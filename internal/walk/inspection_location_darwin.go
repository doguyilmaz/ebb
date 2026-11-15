package walk

/*
#include <stdlib.h>
#include "inspection_location_darwin.h"
*/
import "C"

import (
	"syscall"
	"unsafe"
)

func inspectionLocationStat(path string) (inspectionLocationStamp, error) {
	name := C.CString(path)
	defer C.free(unsafe.Pointer(name))
	var value C.ebb_inspection_location
	if code := C.ebb_inspection_location_stat(name, &value); code != 0 {
		return inspectionLocationStamp{}, syscall.Errno(code)
	}
	return inspectionLocationStamp{device: uint64(value.device), inode: uint64(value.inode), extended: uint64(value.extended), size: int64(value.size), modified: int64(value.modified), changed: int64(value.changed), mode: uint32(value.mode), flags: uint32(value.flags), owner: uint32(value.owner), group: uint32(value.group), mount: value.mount != 0}, nil
}
