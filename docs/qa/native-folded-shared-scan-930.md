# Reopening scans with many folded hardlinks and clones

The packaged 929 engine scanned two directories containing 640 hardlink pairs (1,280 entries) and saved the result. A second process opening that result with `ebb top` reported that the saved tree was corrupt and asked for a new scan. A separate fixture of 640 APFS clone pairs reproduced the same fault. Both saved trees contain three directory nodes. Small files are counted inside their folders, but the saved tree also has a record for each shared group.

Build 0.8.684 (930) accounts for folded entries when the group count exceeds the legacy node-based limit. It reads records incrementally and checks that their node references exist. Saving and loading use a single reusable 32-byte buffer for the six fields in a v3 group record.

## Packaged compatibility

- The signed 930 helper opened both original 929 scans in a new process. Each returned two folders of 640 files. Hardlink allocation totaled 2,621,440 bytes and the APFS clone fixture totaled 10,485,760 allocated bytes across both folders. For each fixture, neither folder alone could reclaim the shared storage. The metadata and tree retained identical SHA-256, modification times and inode numbers.
- A 12-pair clone fixture returned the same folder results in both versions. After 930 saved a new full scan of that fixture, 929 reopened it and agreed with 930. Older releases still have their own limit when opening a dense snapshot.
- The full Go suite and the tree and walker race suites passed. Tests cover both group types, old wire field order and integer widths, missing group bytes, impossible counts, invalid node references and a damaged gzip checksum. A dense folded-tree test failed on the previous decoder and passed with the change.

## Local measurements

Five paired trials on the same M2 Pro with alternating release order. The codec benchmark saves to a discard writer and loads a compressed in-memory snapshot. The fixture contains 2,048 folders, 65,536 hardlink groups and 65,536 clone groups. Each process ran five timed operations.

| Median per operation | 929 | 930 |
| --- | ---: | ---: |
| Save time | 34.21 ms | 19.08 ms |
| Save allocations | 786,459 | 28 |
| Save heap bytes allocated | 6.15 MiB | 2.15 MiB |
| Load time | 40.91 ms | 22.38 ms |
| Load allocations | 923,537 | 137,172 |
| Load heap bytes allocated | 16.76 MiB | 12.77 MiB |

Across the complete benchmark processes, including fixture construction, median peak RSS for save was 30.45 → 23.72 MiB and for load was 40.06 → 39.41 MiB. Median process CPU was 278 → 168 ms for save and 370 → 240 ms for load.

A separate end-to-end run used each packaged CLI to fully scan the same 8,192 real hardlink pairs, with a fresh owned state directory for each process. All ten runs counted 16,384 entries and agreed with the allocated blocks of the 8,192 physical originals. Median filesystem walk was 26.10 → 26.89 ms. Median command wall time was 71.29 → 70.41 ms and median process CPU was 81.97 → 80.62 ms. The observed walk times overlapped. These warm-cache measurements do not establish a change in disk traversal speed or whole-app launch time.

[Comparison chart](../../dist/native/Comparisons/929-930/timings.html) · [Raw trials](../../dist/native/Comparisons/929-930/measurements.json).

## Remaining incremental case

A separate walker probe started with 160 one-KiB-or-smaller hardlink pairs in one directory, then removed 158 pairs from its exclusively owned fixture before refreshing that directory. After the change a full walk counted four entries with 8,192 allocated bytes, and its snapshot reopened. The incremental update counted four entries with 16,384 allocated bytes and retained too many historical group records for its two current directory nodes. Its saved result was rejected. This is a writer-side incremental accounting issue. Increasing the decoder limit again would accept incorrect totals. Full-scan output and reading unchanged full snapshots are covered above.
