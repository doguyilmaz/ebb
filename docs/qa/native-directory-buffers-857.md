# Smaller native buffers for ordinary folder reads

Build **0.8.611 / 857** starts metadata-only directory reads with a 64 KiB attribute buffer when the opened descriptor reports a small directory. The accompanying name and entry buffers shrink in the same proportion. The three buffers reserve **272 KiB** instead of **1,088 KiB** on Apple Silicon. Wide directories retain 256 KiB attribute batches. If the size hint underestimated a directory, a dense small batch promotes subsequent reads on the same descriptor.

The size hint affects batch capacity only. The reader still runs through the final empty batch, verifies the same identities, and checks cancellation before each batch and entry. The complete scanner and whole-folder cleanup check retain their original buffer sizes. The batch cursor regression forces an undersized hint and verifies all 1,024 names. The multi-batch regression verifies all 9,000 names and the point where cancellation takes effect.

## Paired observations

Seven measured pairs after a warmup used the signed 856 and 857 helpers on a Mac14,9 with macOS 26.7.1, AC power and warm APFS metadata. Each helper loaded a copy of the same saved bound scan. CPU is cumulative process CPU per request over each workload's batch. Footprint is the lifetime peak sampled at the end of that workload. System activity was higher in the final series and the elapsed ranges overlap.

| Workload | Median request time | Median helper CPU per request | Median peak physical footprint |
| --- | ---: | ---: | ---: |
| 32 entries | 2.29 → 1.34 ms | 1.74 → 1.22 ms | 10.34 → 8.91 MiB |
| 12,000 entries, top 120 | 30.95 → 30.94 ms | 30.82 → 30.69 ms | 10.34 → 10.23 MiB |
| 12,000 entries, Unicode filter | 35.42 → 36.25 ms | 32.24 → 34.58 ms | 10.44 → 10.30 MiB |

The small-folder CPU ranges were 1.47–2.06 and 0.84–1.40 ms. The filtered wide CPU ranges overlap. An exploratory build used 64 KiB attribute batches for every directory and raised the unfiltered wide median from 17.34 to 20.12 ms in that series. The final sizing policy retains the large batch for that workload. The report preserves both series, including outliers, disk I/O, RSS and wakeups.

All responses match by path, count, ranking and metadata. Four per-prefix queries compare every entry in the wide folder beyond the default top 120. All 12,032 payloads and both saved scan files retain their fingerprints, and each owned helper shuts down. The full Go suite, scanner/app/server race suites and seven packaged-helper checks passed. Strict local signature verification passed. The Swift executable matches build 856 after removing signatures from disposable copies. This package reuses that executable and rebuilds the Go helper.

Real cloud-provider directories, cold filesystem caches and UI frame pacing remain open.

[Comparison chart](../../dist/native/Comparisons/856-857/directory.html) · [Final samples](../../dist/native/Comparisons/856-857/paired.json) · [Exploratory samples](../../dist/native/Comparisons/856-857/uniform-64k.json)
