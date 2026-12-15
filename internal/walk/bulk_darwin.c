#include "bulk_darwin.h"

#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <sys/attr.h>
#include <sys/mount.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/vnode.h>
#include <unistd.h>

/* Reject incomplete records rather than publishing zero-filled metadata. */
#define TAKE(dst, p)                                                \
	do {                                                               \
		if ((size_t)(end - (p)) < sizeof(dst)) return -EIO;               \
		memcpy(&(dst), (p), sizeof(dst));                                 \
		(p) += sizeof(dst);                                               \
	} while (0)

/* The FAT driver can report valid but zero bulk allocation for a nonempty
   file. Recheck metadata relative to the same directory without following
   links, and discard it if the observed entry has changed. */
static int ebb_fat_allocation(int fd, const char *name, size_t len, ebb_entry *e) {
	if (len == 0 || name[len] != '\0' || memchr(name, '\0', len) || memchr(name, '/', len)) return EIO;
	struct stat st;
	if (fstatat(fd, name, &st, AT_SYMLINK_NOFOLLOW) != 0) return errno;
	if (!S_ISREG(st.st_mode) || st.st_ino != e->ino || st.st_size < 0 ||
	    (uint64_t)st.st_size != e->logical || st.st_mtimespec.tv_sec != e->mtime) return ESTALE;
	if (st.st_blocks < 0) return EIO;
	if (st.st_flags & SF_DATALESS) {
		e->flags |= SF_DATALESS;
	} else {
		e->alloc = (uint64_t)st.st_blocks * 512;
	}
	return 0;
}

/* Attribute buffers are packed at four-byte alignment, including 64-bit fields. */
static int read_clone(int fd, const char *name, size_t len, ebb_entry *e, struct timespec mtime) {
	if (!len || name[len] || memchr(name, 0, len) || memchr(name, '/', len)) return 0;
	struct attrlist keys = {0};
	keys.bitmapcount = ATTR_BIT_MAP_COUNT;
	keys.commonattr = ATTR_CMN_RETURNED_ATTRS | ATTR_CMN_OBJTYPE | ATTR_CMN_MODTIME |
	                  ATTR_CMN_FLAGS | ATTR_CMN_FILEID;
	keys.fileattr = ATTR_FILE_LINKCOUNT | ATTR_FILE_TOTALSIZE | ATTR_FILE_ALLOCSIZE;
	keys.forkattr = ATTR_CMNEXT_CLONEID | ATTR_CMNEXT_EXT_FLAGS | ATTR_CMNEXT_CLONE_REFCNT;
	struct __attribute__((packed, aligned(4))) {
		uint32_t len;
		attribute_set_t attrs;
		fsobj_type_t type;
		struct timespec modified;
		uint32_t flags;
		uint64_t ino;
		uint32_t links;
		uint64_t logical, alloc, id, ext;
		uint32_t refs;
	} out = {0};
	if (getattrlistat(fd, name, &keys, &out, sizeof(out), FSOPT_NOFOLLOW | FSOPT_ATTR_CMN_EXTENDED) ||
	    out.len != sizeof(out) || out.attrs.commonattr != keys.commonattr ||
	    out.attrs.fileattr != keys.fileattr || out.attrs.forkattr != keys.forkattr ||
	    out.type != VREG || out.ino != e->ino || out.flags != e->flags ||
	    out.modified.tv_sec != mtime.tv_sec || out.modified.tv_nsec != mtime.tv_nsec ||
	    out.logical != e->logical || out.alloc != e->alloc || out.links != e->nlink ||
	    (uint32_t)out.ext != e->ext) return 0;
	e->clone_id = out.id;
	e->clone_refs = out.refs;
	return 1;
}

/* Reads one batch of directory entries. Attributes come packed in a fixed
   order: length, returned set, error, then common attributes in bit order,
   then directory attributes (directories only) or file attributes (everything
   else), then extended (fork) attributes. Even with FSOPT_PACK_INVAL_ATTRS the
   kernel skips the group that does not apply to the entry's type. Fields are
   only 4-byte aligned, hence memcpy. */
int ebb_bulk(int fd, char *buf, size_t cap, ebb_entry *out, int outcap,
             size_t *nameused, int clone_mode, int want_counts) {
	int want_clone = clone_mode == EBB_CLONES_BULK;
	struct attrlist al;
	memset(&al, 0, sizeof al);
	al.bitmapcount = ATTR_BIT_MAP_COUNT;
	al.commonattr = ATTR_CMN_RETURNED_ATTRS | ATTR_CMN_NAME | ATTR_CMN_ERROR | ATTR_CMN_OBJTYPE |
	                ATTR_CMN_MODTIME | ATTR_CMN_FLAGS | ATTR_CMN_FILEID;
	al.dirattr = ATTR_DIR_MOUNTSTATUS | (want_counts ? ATTR_DIR_ENTRYCOUNT : 0);
	al.fileattr = ATTR_FILE_LINKCOUNT | ATTR_FILE_TOTALSIZE | ATTR_FILE_ALLOCSIZE;
	al.forkattr = ATTR_CMNEXT_EXT_FLAGS | (want_clone ? (ATTR_CMNEXT_CLONEID | ATTR_CMNEXT_CLONE_REFCNT) : 0);

	*nameused = 0;
	int n = getattrlistbulk(fd, &al, buf, cap, FSOPT_ATTR_CMN_EXTENDED | FSOPT_PACK_INVAL_ATTRS);
	if (n < 0) return -errno;
	if (n > outcap) return -ENOBUFS;

	char *entry = buf;
	char *bufend = buf + cap;
	int fat = -1;
	for (int i = 0; i < n; i++) {
		ebb_entry *e = &out[i];
		memset(e, 0, sizeof *e);
		char *p = entry;
		uint32_t length;
		if ((size_t)(bufend - p) < sizeof length) return -EIO;
		memcpy(&length, p, sizeof length);
		p += sizeof length;
		if (length < sizeof length || length > (size_t)(bufend - entry)) return -EIO;
		char *end = entry + length;
		attribute_set_t ret;
		TAKE(ret, p);

		uint32_t err = 0;
		TAKE(err, p);
		e->err = (ret.commonattr & ATTR_CMN_ERROR) ? err : 0;

		attrreference_t nref;
		char *nbase = p;
		TAKE(nref, p);
		if (nref.attr_dataoffset < 0 || nref.attr_dataoffset > end - nbase ||
		    nref.attr_length > (size_t)(end - nbase - nref.attr_dataoffset)) return -EIO;
		const char *name = nbase + nref.attr_dataoffset;
		uint32_t nlen = nref.attr_length > 0 ? nref.attr_length - 1 : 0;
		/* The caller consumes these offsets before refilling buf. */
		if (nlen > UINT16_MAX || (nref.attr_length && name[nlen] != '\0')) return -EIO;
		if (!e->err && (!nlen || !(ret.commonattr & ATTR_CMN_NAME))) return -EIO;
		e->name_off = (uint32_t)(name - buf);
		e->name_len = (uint16_t)nlen;
		*nameused += nlen;
		if (e->err != 0) {
			/* An entry that failed carries no further attributes. */
			e->kind = 3;
			entry += length;
			continue;
		}

		fsobj_type_t type;
		struct timespec mtime;
		uint32_t flags;
		uint64_t fileid;
		TAKE(type, p);
		TAKE(mtime, p);
		TAKE(flags, p);
		TAKE(fileid, p);
		e->mtime = mtime.tv_sec;
		e->flags = flags;
		e->ino = fileid;
		switch (type) {
		case VDIR: e->kind = 0; break;
		case VREG: e->kind = 1; break;
		case VLNK: e->kind = 2; break;
		default: e->kind = 3;
		}

		if (type == VDIR) {
			if (want_counts) {
				uint32_t count;
				TAKE(count, p);
				if (ret.dirattr & ATTR_DIR_ENTRYCOUNT) e->children = count;
			}
			uint32_t mstatus;
			TAKE(mstatus, p);
			if ((ret.dirattr & ATTR_DIR_MOUNTSTATUS) && (mstatus & DIR_MNTSTATUS_MNTPOINT)) e->mount = 1;
		} else {
			uint32_t nlink;
			off_t total, alloc;
			TAKE(nlink, p);
			TAKE(total, p);
			TAKE(alloc, p);
			if (ret.fileattr & ATTR_FILE_LINKCOUNT) e->nlink = nlink;
			if (ret.fileattr & ATTR_FILE_TOTALSIZE) e->logical = (uint64_t)total;
			if (ret.fileattr & ATTR_FILE_ALLOCSIZE) e->alloc = (uint64_t)alloc;
			if (type == VREG && e->alloc == 0 && e->logical > 0 && !(e->flags & SF_DATALESS)) {
				if (fat < 0) {
					struct statfs fs;
					if (fstatfs(fd, &fs) != 0) return -errno;
					fat = strcmp(fs.f_fstypename, "msdos") == 0;
				}
				if (fat) e->err = ebb_fat_allocation(fd, name, nlen, e);
			}
		}

		uint64_t cid = 0, ext;
		uint32_t refs = 0;
		if (want_clone) TAKE(cid, p);
		TAKE(ext, p);
		if (want_clone) TAKE(refs, p);
		if (ret.forkattr & ATTR_CMNEXT_EXT_FLAGS) e->ext = (uint32_t)ext;
		if (clone_mode == EBB_CLONES_SELECTIVE && type == VREG) {
			if (!(ret.forkattr & ATTR_CMNEXT_EXT_FLAGS)) return EBB_RETRY_DIRECTORY;
			if (e->alloc && (e->ext & EF_MAY_SHARE_BLOCKS) &&
			    ((flags & SF_DATALESS) || !read_clone(fd, name, nlen, e, mtime))) {
				return EBB_RETRY_DIRECTORY;
			}
		}
		if ((ret.forkattr & ATTR_CMNEXT_CLONEID) && (ret.forkattr & ATTR_CMNEXT_CLONE_REFCNT)) {
			e->clone_id = cid;
			e->clone_refs = refs;
		}
		entry += length;
	}
	return n;
}

int ebb_prevent_materialization(void) {
	if (setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES,
			IOPOL_SCOPE_PROCESS, IOPOL_MATERIALIZE_DATALESS_FILES_OFF) != 0) {
		return errno ? errno : EIO;
	}
	if (getiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_PROCESS)
			!= IOPOL_MATERIALIZE_DATALESS_FILES_OFF) {
		return EIO;
	}
	return 0;
}

int ebb_openat(int dirfd, const char *name, int flags) {
	int fd = openat(dirfd, name, flags);
	return fd < 0 ? -errno : fd;
}
