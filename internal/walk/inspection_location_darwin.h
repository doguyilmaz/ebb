#include <stdint.h>

typedef struct {
    uint64_t device, inode, extended;
    int64_t size, modified, changed;
    uint32_t mode, flags, mount, owner, group;
} ebb_inspection_location;

int ebb_inspection_location_stat(const char *path, ebb_inspection_location *out);
