# Ordering a wide folder after a disk scan

Build **0.8.632 (878)** reuses the existing sibling links when a folder is already in display order. It reverses a strictly reversed list in place. When a changed size leaves two sorted sequences, it merges their links, preserving the previous order of exact ties. Mixed listings continue through the stable sort. That fallback reserves space for the observed number of children and reuses the buffer for subsequent folders.

The sort key for Browse and saved scans is allocated size descending, then raw filename bytes ascending. The tests compare node IDs with a stable reference sort for 1,093 listings of up to six entries. The entries include duplicate names, equal sizes and a filename containing a non-UTF-8 byte. Another regression changes two folders after the initial sort and checks the order of the children that become equal.

## Isolated ordering cost

Seven alternating measured pairs used the same Go benchmark on Apple M2 Pro. Each process restored the same input links outside the timer and ran 32 iterations per case with 32,768 sibling files. The table shows median time and heap bytes allocated per operation. A name-ordered input listing is a useful control because the builder prepends new nodes. Filesystem enumeration order varies.

| Input sibling order | 877 | 878 | Temporary allocation, 877 → 878 |
| --- | ---: | ---: | ---: |
| Already sorted | 0.397 ms | 0.248 ms | 490 → 0 KiB |
| One file grew in a sorted directory | 0.415 ms | 0.331 ms | 490 → 0 KiB |
| Strict reverse | 2.162 ms | 0.270 ms | 490 → 0 KiB |
| Mixed sizes | 4.202 ms | 4.282 ms | 490 → 128 KiB |

The mixed listing used one allocation instead of 21 and took 0.080 ms longer at the median. Scratch allocation here refers to ordering one folder. The stored tree, filesystem reader and the rest of the app have separate costs. [Individual samples](../../dist/native/Comparisons/877-878/finish.json)

## Packaged scans and Stop

The signed helpers used separate temporary homes and the same generated APFS root with 32,768 direct subfolders, each containing a file. Each scenario ran one warm-up and five alternating measured pairs. Stop was requested once the selected-folder scan had reported all pending directories. Each attempt preserved the previous scan ID, saved file contents, inodes and modification times.

Every full scan and incremental refresh in this run compared both helpers’ complete saved-tree fingerprints. The first 50 returned children were checked for size and path order. Each refresh grew a file in a different subfolder. Both helpers refreshed one folder, listed the newly largest folder first, and returned the observed allocation of the changed file.

| Packaged measurement, median | 877 | 878 |
| --- | ---: | ---: |
| Full walk | 569.3 ms | 549.3 ms |
| Full scan request to published result | 608.8 ms | 614.9 ms |
| Helper CPU during full scan | 2.388 s | 2.313 s |
| Incremental walk | 1.03 ms | 0.94 ms |
| Stop request to observed idle | 12.68 ms | 13.54 ms |

The full-scan and Stop wall-time ranges overlapped. The fixture does not establish a general improvement to end-to-end scan or Stop latency. Read/write, wakeup, footprint and resident memory counters accompany the raw samples. [Paired helper measurements and fingerprints](../../dist/native/Comparisons/877-878/packaged.json)

The initial refresh wall times depended strongly on which helper ran first after a file change. A second run enabled stage timing and balanced both builds across six measured pairs. When first, the median change-journal delivery confirmation took 58.2 ms in 877 and 63.4 ms in 878. When second it took 10.7 and 11.3 ms. Saving the last scan took 14.8–17.6 ms across those four sets. The observed delay extends beyond tree ordering and includes confirmation that earlier filesystem changes have arrived. [Stage timings by build and position](../../dist/native/Comparisons/877-878/timing.json)

The final Go suite passed in all 30 packages with tests. The tree, walk, app, server and daemon race suites passed. The macOS app passed strict deep signature verification. This run covers local APFS and the helper boundary. Cold-cache behavior, physical media and UI frame pacing remain separate checks.
