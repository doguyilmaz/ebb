#include "scan_root_darwin.h"
#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <sys/attr.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <unistd.h>

int ebb_scan_root_open(const char *path, int metadata_only) {
    if (setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES,
        IOPOL_SCOPE_PROCESS, IOPOL_MATERIALIZE_DATALESS_FILES_OFF) != 0) return -errno;
    int flags = (metadata_only ? O_EVTONLY : O_RDONLY | O_DIRECTORY)
        | O_CLOEXEC | O_NONBLOCK | O_NOFOLLOW_ANY;
    int fd = open(path, flags);
    return fd < 0 ? -errno : fd;
}

int ebb_scan_root_stat(int fd, ebb_scan_root *out) {
    struct stat st;
    if (fstat(fd, &st) != 0) return errno;
    if (!S_ISDIR(st.st_mode) || (st.st_flags & SF_DATALESS)) return EINVAL;
    struct attrlist attrs = {0};
    attrs.bitmapcount = ATTR_BIT_MAP_COUNT;
    attrs.commonattr = ATTR_CMN_RETURNED_ATTRS;
    attrs.volattr = ATTR_VOL_INFO | ATTR_VOL_UUID;
    struct __attribute__((packed)) {
        uint32_t length;
        attribute_set_t returned;
        unsigned char uuid[16];
    } data = {0};
    if (fgetattrlist(fd, &attrs, &data, sizeof data, FSOPT_PACK_INVAL_ATTRS) != 0) return errno;
    if (data.length != sizeof data || !(data.returned.volattr & ATTR_VOL_UUID)) return ENOTSUP;
    unsigned char nonzero = 0;
    for (int i = 0; i < 16; i++) nonzero |= data.uuid[i];
    if (!nonzero) return ENOTSUP;
    *out = (ebb_scan_root){.device = st.st_dev, .inode = st.st_ino, .generation = st.st_gen};
    memcpy(out->volume, data.uuid, sizeof out->volume);
    return 0;
}
