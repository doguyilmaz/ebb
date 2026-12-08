# Browse maps for wide folders

Build 0.8.626 (872) changes how the helper prepares the disk map when the number of siblings exceeds the visible node budget. Native Browse requests four levels, up to 250 nodes and a minimum share of zero. Build 871 constructed each eligible child and its name before folding the overflow into Other. In 872 a child goes straight into Other once enough earlier siblings have at least as many allocated bytes. A later larger child can still enter the ranking. Ties preserve the stored sibling order, including the position of the synthetic small-files group.

## Local measurements

The five-run Go benchmarks use a finished in-memory scan and the native Browse request parameters. The allocation column counts temporary heap bytes for a single map query.

| Direct children | Median time, 871 → 872 | Heap bytes per query, 871 → 872 | Allocations per query, 871 → 872 |
| ---: | ---: | ---: | ---: |
| 32 | 1.75 → 1.85 µs | 5,778 → 5,778 | 76 → 76 |
| 4,096 | 220 → 24 µs | 737,337 → 40,333 | 8,214 → 512 |
| 32,768 | 2,638 → 99 µs | 6,013,685 → 40,699 | 65,567 → 512 |

Reproduce with `go test ./internal/tree -run '^$' -bench '^BenchmarkBrowseWideFolder$' -benchmem -count=5 -benchtime=200ms`. [Before samples](../../dist/native/Comparisons/871-872/before.txt) · [After samples](../../dist/native/Comparisons/871-872/after.txt)

## Packaged endpoint

Both locally signed helpers reopened identical copies of the persisted scan of 12,000 APFS subfolders, each containing one small file. Six alternating pairs of fresh helper processes ran twelve measured HTTP requests per workload after a warm-up. Wall time includes the local client and JSON decoding. CPU is the helper’s process CPU divided by the request count. Peak footprint includes all preceding work in that process.

| Map request | Median wall time, 871 → 872 | Median helper CPU, 871 → 872 | Median lifetime peak footprint, 871 → 872 |
| --- | ---: | ---: | ---: |
| Native Browse, 12,000 children | 2.17 → 0.88 ms | 3.78 → 1.01 ms | 13.63 → 10.32 MiB |
| One child folder | 0.33 → 0.36 ms | 0.30 → 0.42 ms | 13.63 → 10.62 MiB |
| Root with a 0.5% minimum share | 0.33 → 0.34 ms | 0.31 → 0.38 ms | 13.64 → 10.70 MiB |

Every decoded response matched across builds and repetitions. The 248 individually named rows and the 11,752 entries grouped in Other accounted for the root allocation. Digests of all source file contents and their identities, plus both persisted scan files, matched after the run. All Go packages passed. The tree and server tests also passed with the race detector. A focused regression compares every field with a full stable ranking at each budget, both before and after finalizing the tree, including ties, zero-byte entries, filtered rows and small files. [Paired samples](../../dist/native/Comparisons/871-872/paired.json)

## Foreground navigation

Three measured launches per signed build followed a warm-up, alternating order on the same saved 16,800-file fixture. The probe moved the pointer over Blocks and Columns, clicked into folders and returned to their parent. All 60 measured actions reached the expected content with stable outer window bounds and an unobscured foreground window. Saved source fingerprints matched and all owned helpers exited. Each timing below is the median elapsed time from input to the first sampled content change.

| Build | Open Browse | Enter in Blocks | Enter in Columns | Parent in Blocks | Parent in Columns |
| --- | ---: | ---: | ---: | ---: | ---: |
| 871 | 147.4 ms | 103.7 ms | 63.7 ms | 79.0 ms | 82.3 ms |
| 872 | 142.3 ms | 99.2 ms | 77.4 ms | 69.8 ms | 101.2 ms |

The packaged HTTP experiment measures the map request on a single very wide folder. Foreground navigation also includes fetching the file list, updating selection and drawing the result on a differently shaped tree. Three samples per action cannot establish a general frame-pacing improvement. [Navigation samples](../../dist/native/Comparisons/871-872/navigation.json.gz)
