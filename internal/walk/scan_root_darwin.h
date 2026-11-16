#include <stdint.h>

typedef struct {
    uint64_t device, inode;
    uint32_t generation;
    unsigned char volume[16];
} ebb_scan_root;

int ebb_scan_root_open(const char *path, int metadata_only);
int ebb_scan_root_stat(int fd, ebb_scan_root *out);
