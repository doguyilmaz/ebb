# Scan history preparation

Build **0.8.466 /712** reduces the work needed to turn a completed scan into a history snapshot. The tree gathers qualifying directory records under one read lock and builds each full path once. The display mapping and lexicographic sort still run on the detached result. The snapshot keeps the same directory fields, allocated-size threshold and gzip/gob encoding.

The source benchmark uses an Apple M2 Pro running macOS 26.7.1 on AC power. Five samples per case use a generated tree of 101,001 directories and 100,000 files, with a 10 MiB history threshold. Durations include building and sorting the history list. Heap allocation is cumulative per call.

| Qualified directories | Stage time 711 → 712 | Heap allocation 711 → 712 | Allocations 711 → 712 |
| --- | ---: | ---: | ---: |
| Root only | 37.0 → 10.1 µs | 29,040 → 12,976 B | 1,015 → 13 |
| All 101,001 | 23.23 → 13.21 ms | 24.56 → 13.28 MB | 504,040 → 101,038 |

```sh
go test ./internal/history -run '^$' -bench '^BenchmarkFromTree$' -benchmem -benchtime=650ms -count=5
```

The CPU profile of the baseline shows repeated directory-node materialization during threshold traversal. The intermediate path-only implementation takes 19.47 ms and allocates 16.51 MB in the all-qualified case. The final implementation also omits the intermediate names and full node reads. The focused checks cover UTF-8 and non-UTF-8 path bytes, both spellings of a root slash, deep traversal beyond the inline buffer, exact inclusion at the threshold, removed directories, transformed sort order, allocated and unique bytes, file totals, and modification times.

## Signed helpers

Seven alternating pairs followed one warm-up per build. Each fresh helper scanned the same warm local APFS fixture with 40 branches, 60 levels per branch and a 12 MiB file per leaf. All 2,401 folders met the history threshold. The opt-in stage timer matched the published scan ID. CPU and memory figures are for the full helper process.

| Median | 711 | 712 |
| --- | ---: | ---: |
| Build history | 4.14 ms | 1.48 ms |
| Filesystem walk | 52.54 ms | 52.89 ms |
| Full CLI wall time | 116.12 ms | 109.23 ms |
| Process CPU time | 0.26 s | 0.25 s |
| Peak RSS | 32.69 MiB | 31.14 MiB |
| Peak physical footprint | 15.52 MiB | 15.38 MiB |

The history stage improved in every pair. The full scan includes other varying stages, including volume and findings inspection. The Go heap savings above measure allocation churn. The signed measurements report the process peaks separately.

Both signed helpers decoded snapshots written by both releases and returned the same **no change** result and the same 12 MiB growth in the correct folder. Each fixture file matched its starting hash. Strict signatures and all six packaged bound scan and duplicate checks passed.

The independent wide workload ran five paired tests over 55,032 files and 55,279 directories. All runs verified matching entry counts, allocated bytes and exact duplicate groups. The reviewed copies returned byte-identically after Trash and Undo. Full scan wall time was 1,207 → 1,234 ms at the median, with overlapping ranges and changes in both directions across pairs. The paired filesystem walk explains most of the differences. Median CPU time was 4.95 → 5.01 s and peak RSS was 44.0 → 42.6 MiB. The wide suite does not establish an overall throughput gain. [Raw stage, process and file-operation samples](native-history-scan-712.json).

All 30 Go test packages passed with macOS’s default temporary directory, and the tree and history packages passed under the race detector. The initial run under an explicitly configured `/private/tmp` directory hit the existing aliases in app test fixtures. The unmodified 711 production source reproduced the two focused controls under the same path. [Prior alias investigation](native-online-only-scan-678.md).

These runs measure the helper. Foreground macOS rendering, interaction, energy and whole-app lifetime measurements remain open.
