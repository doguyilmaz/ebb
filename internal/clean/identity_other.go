//go:build !darwin

package clean

import (
	"fmt"
	"syscall"
)

func objectIdentity(st *syscall.Stat_t) string {
	return fmt.Sprintf("%x:%x", st.Dev, st.Ino)
}
