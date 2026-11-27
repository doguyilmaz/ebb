#include <stdint.h>

typedef struct {
    uint64_t device, inode;
    uint32_t generation;
    unsigned char volume[16];
} ebb_scan_root;

enum {
    EBB_SCAN_ROOT_DATALESS = -1,
    EBB_SCAN_ROOT_NO_VOLUME_ID = -2,
};

int ebb_scan_root_open(const char *path, int metadata_only);
int ebb_scan_root_stat(int fd, ebb_scan_root *out);
int ebb_read_volume_uuid(int fd, unsigned char volume[16]);
