//go:build darwin && cgo

package plist

/*
#cgo CFLAGS: -fobjc-arc
#cgo LDFLAGS: -framework Foundation
#include <stdlib.h>
#include "strings_darwin.h"
*/
import "C"

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"os"
	"syscall"
	"unsafe"
)

func nativeDictionaryJSON(data []byte) []byte {
	out := C.ebb_plist_dictionary_json(unsafe.Pointer(unsafe.SliceData(data)), C.size_t(len(data)))
	if out == nil {
		return nil
	}
	defer C.free(unsafe.Pointer(out))
	return []byte(C.GoString(out))
}

func nativeStringsFile(ctx context.Context, path string, keys []string) (map[string]string, bool, error) {
	if err := ctx.Err(); err != nil {
		return nil, true, err
	}
	if info, err := os.Stat(path); err == nil && !info.Mode().IsRegular() {
		return nil, true, errors.New("property list must be a regular file")
	}
	f, err := os.OpenFile(path, os.O_RDONLY|syscall.O_NONBLOCK, 0)
	if err != nil {
		return nil, false, nil
	} // Preserve Env's portable/mock fallback.
	defer f.Close()
	if info, err := f.Stat(); err != nil || !info.Mode().IsRegular() {
		return nil, true, errors.New("property list must be a regular file")
	}
	const limit = 16 << 20
	data, err := io.ReadAll(io.LimitReader(f, limit+1))
	if err != nil {
		return nil, true, err
	}
	if len(data) > limit {
		return nil, true, errors.New("property list exceeds 16 MiB")
	}
	result, err := nativeStringsData(data, keys)
	if err == nil {
		err = ctx.Err()
	}
	return result, true, err
}

func nativeStringsBytes(data []byte, keys []string) (map[string]string, bool, error) {
	values, err := nativeStringsData(data, keys)
	return values, true, err
}

func nativeStringsData(data []byte, keys []string) (map[string]string, error) {
	if len(data) == 0 {
		return nil, errors.New("empty property list")
	}
	keyJSON, err := json.Marshal(append([]string{}, keys...))
	if err != nil {
		return nil, err
	}
	ckeys := C.CString(string(keyJSON))
	defer C.free(unsafe.Pointer(ckeys))
	return decodeStringFields(C.ebb_plist_strings(unsafe.Pointer(&data[0]), C.size_t(len(data)), ckeys))
}

func nativeBinaryLaunchAgent(data []byte) (map[string]string, bool, uint64, error) {
	var simple C.bool
	var keys C.size_t
	fields, err := decodeStringFields(C.ebb_plist_binary_launch_agent(unsafe.Pointer(&data[0]), C.size_t(len(data)), &simple, &keys))
	return fields, bool(simple), uint64(keys), err
}

func decodeStringFields(output *C.char) (map[string]string, error) {
	if output == nil {
		return nil, errors.New("invalid property list dictionary")
	}
	defer C.free(unsafe.Pointer(output))
	var values map[string]string
	err := json.Unmarshal([]byte(C.GoString(output)), &values)
	return values, err
}
