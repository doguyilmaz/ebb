//go:build darwin

package dupes

/*
#include <sys/resource.h>
#include <errno.h>
static int ebb_duplicate_local_reads(void) {
    if (setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_PROCESS,
                      IOPOL_MATERIALIZE_DATALESS_FILES_OFF) != 0) return errno ? errno : EIO;
    if (getiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_PROCESS)
        != IOPOL_MATERIALIZE_DATALESS_FILES_OFF) return EIO;
    return 0;
}
*/
import "C"

import (
	"fmt"
	"os"
	"syscall"
)

func prepareContentRead() error {
	if code := C.ebb_duplicate_local_reads(); code != 0 {
		return fmt.Errorf("disable automatic cloud downloads before reading: %w", syscall.Errno(code))
	}
	return nil
}

func locallyAvailable(info os.FileInfo) bool {
	st, ok := info.Sys().(*syscall.Stat_t)
	return ok && st.Flags&0x40000000 == 0
}
