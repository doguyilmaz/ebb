# Shared files after an incremental scan · build 931

**Builds tested** — 0.8.684 (930) and 0.8.685 (931), on local APFS. Each packaged helper used an isolated sandbox home and the same identity-bound test directory. The fixture created 160 pairs of 1 KiB hard links, completed a full scan, removed 158 pairs and waited for the change journal before requesting a refresh.

| Measurement | Build 930 | Build 931 |
| --- | ---: | ---: |
| Files remaining | 4 | 4 |
| Physical allocation reported by incremental scan | 16 KiB | 8 KiB |
| Physical allocation reported by subsequent full scan | 8 KiB | 8 KiB |
| Independent allocation from the two surviving inodes | 8 KiB | 8 KiB |

One observed 931 refresh took 77.65 ms wall time and 24.01 ms of helper CPU, with 29.39 MiB resident immediately afterward. This sample establishes the response and resource use for this fixture only. UI frame pacing and long-session retention require separate measurements.

The walker now rebuilds shared groups from observed directory entries. Independent sharing regions can refresh separately. If old and new members cannot be distinguished across the refreshed boundary, the scan walks the selected root again. Reopened v3 snapshots lack the in-memory member-directory index, so their first changed refresh may require a full scan. Unchanged snapshots can still be reused.

Four hard-link scenarios failed before the change and now agree with a full traversal, including same-folder pairs, split ownership, an outside copy and a new link to an untouched file. The tests also serialize and reload the updated results. Two real APFS clone cases passed, together with the test that checks a disjoint refresh reads only the changed directory.

The full Go suite and race tests for tree, walk and app passed. The prepared bundle passed strict signature verification. Packaged checks for app inspection, review, reset, removal and undo passed against disposable fixtures.
