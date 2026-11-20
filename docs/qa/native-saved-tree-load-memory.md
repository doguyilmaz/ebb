# Saved scan loading and allocations

Prepared **0.8.185 /431** from `b11cd45`. The gzip v3 reader decodes each integer column from bounded windows in its existing buffered reader. The writer uses the same format. The decoder checks the saved version, field bounds, tree references and gzip trailer.

## Measurements

Apple M2 Pro, macOS 26.7.1. The old source generated both compressed v3 files using the existing synthetic-tree fixture, ten files per directory. The same files were opened by both test binaries. Four blocks of eight measurements alternated the old and new binaries. Each block began with two untimed reads. Each measured read started with no retained tree and excluded the preceding garbage collection. The files were warm in the operating system's cache. Allocation figures use the change in Go's cumulative allocated bytes divided by the number of reads, including runtime overhead during the block.

| Saved tree | Allocated per read, before → after | Median, before → after | p95, before → after |
| --- | ---: | ---: | ---: |
| 1,101,001 nodes | 184.21 → 95.14 MB | 147.09 → 146.17 ms | 155.11 → 168.11 ms |
| 33,031 nodes | 6.86 → 3.18 MB | 4.68 → 4.38 ms | 4.83 → 4.45 ms |

Each comparison preserved the exact checked file path, size, root totals and node count. Enlarging the compressed-input buffer on its own showed no repeatable benefit and stayed out of the change. The large file retained a similar median with a variable tail. Peak resident memory of a test process that loads the tree three times fell from 152.0 to 103.8 MB median for the large file and from 14.6 to 10.9 MB for the small one, across 16 alternating runs each with no overlap between the ranges. That process's wall time showed no change beyond noise. App launch time and frame pacing remain open.

## Validation

Tree tests compare all node values and traversal indexes across multi-window columns. They also exercise signed timestamps and Unicode paths, reject incomplete columns and reject a damaged gzip checksum.

All 30 Go packages with tests passed. The tree, app, server and walk suites also passed with the race detector.

In an isolated home the packaged 0.8.185 helper loaded the saved scan and children written by the 0.8.184 helper without rewriting either saved file. After one byte of the gzip footer was changed it rejected the saved tree without rescanning or changing the fixture. The package signature check passed.
