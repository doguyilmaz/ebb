# Memory during wide scans

Build **0.8.308 /554** queues each subfolder's name alongside its parent's existing path. The reader assembles the complete path when it starts the job. Each popped slot drops its references immediately, allowing Go to reclaim paths after the reader finishes. Readers take the newest pending job and release its parent descriptor after reading.

## Workloads

- **Wide:** 46,000 empty siblings below two long parent components, 46,003 directories total. This puts many names in the pending queue at the same time.
- **Folder-heavy:** 16,081 directories and 48,003 file entries, including a sparse file, a hard-link pair and a link to another folder.
- **File-heavy:** 65 directories and 51,200 one-byte files.

Each helper runs `scan ROOT --full --json` in a separate sandbox and uses its default reader count. The fixtures are on local APFS on an Apple M2 Pro. The measurements alternate helper and fixture order after two warm-ups. The walk timer is the helper's reported scan duration. Wall time includes starting the CLI process and writing its result. CPU time, peak memory footprint and maximum resident set size come from `/usr/bin/time -lp`.

## Paired packaged-helper measurements

Medians from 11 measured runs per fixture with the signed helpers. Arrows show 553 → 554.

| Workload | Peak memory footprint | Maximum RSS | Walk | Wall time | CPU time |
| --- | ---: | ---: | ---: | ---: | ---: |
| Wide | 66.42 → 48.05 MiB | 81.67 → 65.16 MiB | 730.21 → 746.80 ms | 795.47 → 813.31 ms | 2.95 → 3.07 s |
| Folder-heavy | 18.25 → 18.52 MiB | 33.78 → 34.23 MiB | 265.86 → 226.97 ms | 317.65 → 280.93 ms | 1.18 → 1.03 s |
| File-heavy | 12.84 → 12.86 MiB | 28.20 → 28.09 MiB | 53.52 → 53.35 ms | 103.87 → 99.46 ms | 0.22 → 0.22 s |

The wide scan used **27.7% less peak memory**. All 11 footprint samples were below the lowest 553 observation. Wall time increased 2.2% at the median in that fixture. The two denser fixtures had overlapping wall-time ranges between builds. In a separate 553 CPU profile of the folder-heavy fixture, directory opening accounted for 68% of sampled CPU time. Cold metadata, external volumes and long-lived desktop memory remain separate measurement scopes.

The wide footprint samples, in MiB, were **62.3, 61.7, 65.3, 67.3, 66.4, 66.5, 62.8, 67.3, 68.3, 62.6, 68.3** for 553 and **48.5, 48.0, 47.0, 50.0, 43.9, 46.4, 49.4, 47.0, 49.9, 46.6, 48.2** for 554.

An isolated queue probe holds a drained queue of 46,000 former jobs alive across Go garbage collection. Its additional live heap drops from **21.43 to 2.59 MiB** across five runs per implementation. The probe uses complete path strings to measure the effect of releasing popped slots by itself.

## Correctness

- Each scan reported the expected file and directory counts and the same allocation totals, findings and problem counts. The saved-tree comparison checked paths, child ordering and node metrics on the wide and file-heavy fixtures. The folder-heavy tree matched in a one-reader control, including the hard-link group and sparse file. In parallel scans the first observed link determines which containing folder receives its block allocation.
- All 30 Go test packages passed, as did `go vet ./...` and the walk, app and server race suites. The queue regression verifies release of references, LIFO ordering and shutdown of an empty queue.
- The prepared bundle passed strict signature validation. The recorded hashes for the 553 desktop executable, helper and property list matched.
- The packaged-helper smoke test covered bound selection, rescan, replacement refusal, preservation of both source directories and explicit recovery. A separate bound scan through the native API compared the complete saved tree of 46,003 directories between the two signed helpers.
- `EbbNativeSmoke` passed with the packaged 554 helper in an isolated home. It covered exact review targets, Trash and byte-for-byte Undo, duplicate keeper revalidation and concurrent launcher ownership.
