//go:build darwin && cgo

package apps

/*
#include <sys/types.h>
#include <sys/acl.h>
#include <errno.h>

static int ebb_no_extended_acl(int fd) {
	acl_t acl = acl_get_fd_np(fd, ACL_TYPE_EXTENDED);
	if (acl == NULL) {
		return errno == ENOENT;
	}
	acl_free(acl);
	return 0;
}
*/
import "C"

const canCheckLaunchAgentACL = true

func noLaunchAgentACL(fd uintptr) bool {
	return C.ebb_no_extended_acl(C.int(fd)) != 0
}
