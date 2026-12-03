#include "inspection_location_darwin.h"
#include "scan_root_darwin.h"

#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <sys/attr.h>
#include <sys/stat.h>
#include <unistd.h>

/* Descriptor metadata only, including native File Provider sync-root flags.
   No file contents are opened for reading. A replaced parent link is refused. */
int ebb_inspection_location_stat(const char *path, int bind_volume, ebb_inspection_location *out) {
    int fd = open(path, O_EVTONLY | O_NONBLOCK | O_CLOEXEC | O_NOFOLLOW_ANY);
    if (fd < 0) return errno;
    struct stat before;
    if (fstat(fd, &before) != 0) {
        int err = errno;
        close(fd);
        return err;
    }
    struct attrlist attrs = {0};
    attrs.bitmapcount = ATTR_BIT_MAP_COUNT;
    attrs.commonattr = ATTR_CMN_RETURNED_ATTRS | ATTR_CMN_FLAGS | ATTR_CMN_FILEID;
    attrs.dirattr = S_ISDIR(before.st_mode) ? ATTR_DIR_MOUNTSTATUS : 0;
    attrs.forkattr = ATTR_CMNEXT_EXT_FLAGS;
    char data[128] = {0};
    if (fgetattrlist(fd, &attrs, data, sizeof data, FSOPT_ATTR_CMN_EXTENDED | FSOPT_PACK_INVAL_ATTRS) != 0) {
        int err = errno;
        close(fd);
        return err;
    }
    unsigned char volume[16] = {0};
    if (bind_volume) {
        int result = ebb_read_volume_uuid(fd, volume);
        if (result != 0) {
            close(fd);
            return result == EBB_SCAN_ROOT_NO_VOLUME_ID ? ENOTSUP : result;
        }
    }
    close(fd);
    uint32_t length;
    memcpy(&length, data, sizeof length);
    size_t required = sizeof length + sizeof(attribute_set_t) + sizeof(uint32_t) + sizeof(uint64_t)
        + (S_ISDIR(before.st_mode) ? sizeof(uint32_t) : 0) + sizeof(uint64_t);
    if (length < required || length > sizeof data) return EIO;
    attribute_set_t returned;
    char *p = data + sizeof length;
    memcpy(&returned, p, sizeof returned);
    p += sizeof returned;
    if ((returned.commonattr & (ATTR_CMN_FLAGS | ATTR_CMN_FILEID)) != (ATTR_CMN_FLAGS | ATTR_CMN_FILEID)
        || !(returned.forkattr & ATTR_CMNEXT_EXT_FLAGS)
        || (S_ISDIR(before.st_mode) && !(returned.dirattr & ATTR_DIR_MOUNTSTATUS))) return ENOTSUP;
    uint32_t flags, mount = 0;
    uint64_t inode, extended;
    memcpy(&flags, p, sizeof flags); p += sizeof flags;
    memcpy(&inode, p, sizeof inode); p += sizeof inode;
    if (S_ISDIR(before.st_mode)) { memcpy(&mount, p, sizeof mount); p += sizeof mount; }
    memcpy(&extended, p, sizeof extended);
    if (inode != before.st_ino || flags != before.st_flags) return EAGAIN;
    *out = (ebb_inspection_location){
        .device = before.st_dev, .inode = inode, .extended = extended,
        .size = before.st_size,
        .modified = before.st_mtimespec.tv_sec * 1000000000LL + before.st_mtimespec.tv_nsec,
        .changed = before.st_ctimespec.tv_sec * 1000000000LL + before.st_ctimespec.tv_nsec,
        .mode = before.st_mode, .flags = flags, .mount = (mount & DIR_MNTSTATUS_MNTPOINT) != 0,
        .owner = before.st_uid, .group = before.st_gid
    };
    memcpy(out->volume, volume, sizeof volume);
    return 0;
}
