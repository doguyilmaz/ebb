//go:build darwin

package walk

/*
#include <sys/resource.h>
*/
import "C"

import "runtime"

const readerThrottlePolicy = C.IOPOL_THROTTLE

func currentReaderIOPolicy() C.int {
	return C.getiopolicy_np(C.IOPOL_TYPE_DISK, C.IOPOL_SCOPE_THREAD)
}

func applyReaderIOPolicy(policy C.int) bool {
	return C.setiopolicy_np(C.IOPOL_TYPE_DISK, C.IOPOL_SCOPE_THREAD, policy) == 0
}

func beginReaderIOPolicy(gentle bool) func() {
	policy := C.int(C.IOPOL_UTILITY)
	if gentle {
		policy = readerThrottlePolicy
	}
	runtime.LockOSThread()
	previous := currentReaderIOPolicy()
	if previous < 0 || !applyReaderIOPolicy(policy) {
		runtime.UnlockOSThread()
		return func() {}
	}
	return func() {
		// If restoration fails, let the worker exit without returning this
		// thread to Go's scheduler with the scan policy still set.
		if applyReaderIOPolicy(previous) {
			runtime.UnlockOSThread()
		}
	}
}
