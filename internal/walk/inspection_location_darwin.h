#include <stdint.h>

typedef struct {
    uint64_t device, inode, extended;
    int64_t size, modified, changed;
    uint32_t mode, flags, mount, owner, group;
    unsigned char volume[16];
} ebb_inspection_location;

int ebb_inspection_location_stat(const char *path, int bind_volume, ebb_inspection_location *out);
