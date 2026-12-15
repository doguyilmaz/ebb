#include <stddef.h>
#include <stdint.h>

typedef struct {
	uint64_t ino, alloc, logical, clone_id;
	int64_t mtime;
	uint32_t nlink, flags, ext, name_off, err, clone_refs;
	uint16_t name_len;
	uint8_t kind, mount;
	uint32_t children;
} ebb_entry;

enum { EBB_CLONES_OFF, EBB_CLONES_BULK, EBB_CLONES_SELECTIVE };
enum { EBB_RETRY_DIRECTORY = -4096 };

int ebb_bulk(int fd, char *attrbuf, size_t attrcap, ebb_entry *out, int outcap,
             size_t *nameused, int clone_mode, int want_counts);
/* Establish and verify the no-download policy; returns errno on failure. */
int ebb_prevent_materialization(void);
/* openat; returns the descriptor or -errno. */
int ebb_openat(int dirfd, const char *name, int flags);
