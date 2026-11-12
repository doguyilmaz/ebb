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
	"unsafe"
)

func nativeStringsFile(ctx context.Context, path string, keys []string) (map[string]string, bool, error) {
	if err := ctx.Err(); err != nil {
		return nil, true, err
	}
	f, err := os.Open(path)
	if err != nil {
		return nil, false, nil
	} // Preserve Env's portable/mock fallback.
	defer f.Close()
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
	output := C.ebb_plist_strings(unsafe.Pointer(&data[0]), C.size_t(len(data)), ckeys)
	if output == nil {
		return nil, errors.New("invalid property list dictionary")
	}
	defer C.free(unsafe.Pointer(output))
	var values map[string]string
	err = json.Unmarshal([]byte(C.GoString(output)), &values)
	return values, err
}
