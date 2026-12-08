# Apps Library on return to the workspace

Build 0.8.677 (923) keeps a fully covered application library under observation when the user visits Storage or another workspace. Build 0.8.676 (922) retained the stream between Apps tabs, but leaving Apps closed it. Returning opened a new stream whose initial event requested the whole catalogue.

When the new stream stays healthy, going back to an unchanged Library checks the identity of its watched directories on the native utility queue. Changes arriving while another page is visible are remembered and read when Library can display the result. Incomplete watch coverage still requires a fresh attempt. Replacing the client, replacing a root at the same path or retargeting its symlink invalidates the retained observation. The selected application's file inspection and the checks for approving a removal run independently.

## Correctness checks

- Mounted workspace with an instrumented catalogue transport. A quiet round trip preserves the listing and watch. Real invalidation messages while another Apps tab or Storage is visible wait until return. The connection transition drains the watch.
- In-flight catalogue response held across a section change. The old response cannot publish. The subsequent eligible read sees the new catalogue.
- Native observation over temporary directories on APFS. Changing the directory inode at the same path or changing an alias target invalidates coverage. Untouched directories and covered descendants keep their existing observation.
- Mounted replacement during an absence. With the same list of paths but a different directory identity, returning to the Library shuts down the old stream, opens its replacement and issues exactly one more catalogue request.
- 61 XCTest cases and 23 Swift Testing cases passed in the affected Library, native observation, page retention and inspection workspace suites.

## Signed navigation comparison

Two measured launches per build, after a warm-up for each. Each measured launch made three foreground pointer round trips through Storage → Apps → Updates → Library → Storage with 128 temporary app bundles. Every destination passed its content checks. Window bounds were unchanged within all 48 measured transitions. The probe samples changed window content and process resources. It does not measure input readiness or prove that a visual change blocked interaction.

| Median observation | 922 | 923 |
| --- | ---: | ---: |
| Return from Storage to Apps, first changed frame (4 returns per build, first entries excluded) | 120.6 ms | 110.2 ms |
| Same return, last changed frame in the capture | 686.4 ms | 680.8 ms |
| Return from Updates to Library, first / last changed frame (6 per build) | 60.3 / 120.8 ms | 61.7 / 120.7 ms |
| Desktop CPU per three full round trips | 3,293 ms | 3,220 ms |
| Helper CPU per three full round trips | 771 ms | 723 ms |
| Desktop / helper median sampled footprint | 69.39 / 12.64 MiB | 68.71 / 11.78 MiB |

The small sample supports eliminating a redundant catalogue read, which the mounted tests verify directly. The late visual changes on Apps reentry persisted in both builds. CPU readings cover the entire route, including Updates and Storage. This comparison does not establish a general speedup, idle power reduction or leak clearance. [Paired process and navigation samples](../../dist/native/Comparisons/922-923/navigation.json).

A separate 923 recording sampled successive frames at 4,650 workspace pixels. On the measured return from Storage, the last frame with a change above the probe’s 24-level channel threshold was at 182 ms (82 sample points). Across the later changes at 607–678 ms, the largest individual channel delta was four levels. The warm-up return also showed its last above-threshold change early, at 190 ms. This explains how the raw content signature can keep changing well after the main visual update. Pinpointing a particular control or measuring when it first accepts input requires a separate interaction test. [Pixel and display timestamps](../../dist/native/Comparisons/922-923/pixels.json).
