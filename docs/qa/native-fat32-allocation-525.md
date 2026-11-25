# FAT32 allocation in native scans

The macOS bulk reader reported zero allocated bytes for a 2,170,000-byte file on a mounted FAT32 image. A descriptor-relative stat of the same file reported 4,239 allocated 512-byte blocks. The snapshot folded the file below the large-file threshold, so Browse omitted it from the size-filtered list.

Build **0.8.279 /525** rechecks regular nonempty files with zero bulk allocation on `msdos` volumes. The recheck stays relative to the open directory, uses no-follow metadata lookup and checks the observed inode, logical size and modification time. An entry that changed or could not be read reaches the existing unreadable-entry handling. Dataless entries bypass the allocation recheck. The full walk and live directory visitor share the same implementation.

## Signed package verification

- Build 524 produced the incorrect saved FAT32 result. Build 525 loaded that result and a normal rescan of the same bound selection recorded 2,170,368 allocated bytes. The file appeared in the size-filtered list, and directory rows and item details agreed with stat for the large, small and empty fixtures.
- ExFAT and APFS passed the same bound scan and live directory checks. APFS also retained zero allocated bytes for an entirely sparse file with 3 MiB of logical length. All fixture content hashes matched, operation history stayed empty and the prior app bundle hashes matched.
- The opt-in `EBB_TEST_FAT32=1 go test ./internal/walk -run '^TestMountedFAT32Allocation$'` uses a disposable FAT32 image. It checks stored allocation, folded small bytes and live stat parity. The signed helper also passed the bound-selection smoke covering saved-result retention and replacement recovery.
- The serial Go suite passed across 30 packages with 803 tests and 468 subtests passing and six tests skipped. The focused race run covered the mounted FAT32 image, bound directory replacement and cloud placeholder handling. A parallel suite run had one FSEvents timeout. The same test passed during the serial suite.

## Scan measurements

Warm, alternating builds, 18 samples per version on one Mac. The APFS fixture had 24,000 ordinary files and 100 entirely sparse files. The FAT32 fixture had 3,000 ordinary files. The timers cover enumeration and tree building.

| Filesystem | Operation | Before | After |
| --- | --- | ---: | ---: |
| APFS | Bulk enumeration | 34.24 ms | 33.19 ms |
| APFS | Tree, eight workers | 25.62 ms | 25.10 ms |
| FAT32 | Bulk enumeration | 47.77 ms | 66.90 ms |
| FAT32 | Tree, eight workers | 47.47 ms | 53.68 ms |

The FAT32 fixture's bulk total went from zero to 15,564,800 bytes and matched a separate stat-based enumeration. APFS totals stayed identical. The FAT32 timings include the extra metadata work. Physical media, FAT16 and live File Provider transitions remain unverified.
