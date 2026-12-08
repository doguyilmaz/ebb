//go:build darwin && cgo

package sys

/*
#cgo CFLAGS: -fobjc-arc
#cgo LDFLAGS: -framework AppKit -framework CoreServices
#include <stdlib.h>
#include "application_locations_darwin.h"
*/
import "C"

import (
	"bytes"
	"context"
	"errors"
	"unsafe"
)

func processApplicationIdentifier(ctx context.Context, process ProcessIdentity) (string, error) {
	if err := ctx.Err(); err != nil {
		return "", err
	}
	value := C.ebb_running_application_identifier(C.int(process.PID), C.uint64_t(process.Started), C.uint32_t(process.UID))
	if value == nil {
		return "", errors.New("the running application identity could not be verified")
	}
	defer C.free(unsafe.Pointer(value))
	if err := ctx.Err(); err != nil {
		return "", err
	}
	return C.GoString(value), nil
}

func applicationLocations(ctx context.Context, identifier string) ([]string, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if !validApplicationLookupIdentifier(identifier) {
		return nil, errors.New("application identifier cannot be queried safely")
	}
	state := C.ebb_locations_cancel_new()
	if state == nil {
		return nil, errors.New("native application lookup could not allocate its owner")
	}
	defer C.ebb_locations_cancel_free(state)
	name := C.CString(identifier)
	defer C.free(unsafe.Pointer(name))
	stop, joined := make(chan struct{}), make(chan struct{})
	go func() {
		defer close(joined)
		select {
		case <-ctx.Done():
			C.ebb_locations_cancel_set(state)
		case <-stop:
		}
	}()
	result := C.ebb_known_application_locations(name, state)
	close(stop)
	<-joined // The cancellation callback cannot outlive its C owner.
	defer C.ebb_locations_result_free(result)
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if result.status != 0 {
		if result.status == 2 {
			return nil, errors.New("registered/indexed application lookup reached its bounds")
		}
		if result.status == 4 {
			return nil, errors.New("registered/indexed application lookup did not settle within five seconds")
		}
		return nil, errors.New("registered/indexed application locations could not be checked")
	}
	if result.count > 256 || result.bytes > 1<<20 || result.count > 0 && result.paths == nil {
		return nil, errors.New("native application lookup returned unsupported results")
	}
	if result.count == 0 {
		return []string{}, nil
	}
	data := C.GoBytes(unsafe.Pointer(result.paths), C.int(result.bytes))
	parts := bytes.Split(data, []byte{0})
	if len(parts) != int(result.count)+1 || len(parts[len(parts)-1]) != 0 {
		return nil, errors.New("native application lookup returned malformed paths")
	}
	paths := make([]string, 0, result.count)
	for _, path := range parts[:len(parts)-1] {
		paths = append(paths, string(path))
	}
	return paths, nil
}
