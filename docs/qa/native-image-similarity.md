# Native image similarity runtime

November 17, 2026. Source `8d2e011`. This is runtime groundwork for visual search, not a shipped Similar photos screen. Latest prepared comparison app remains **0.8.141 /387**; no package or marketing/build version was changed for this foundation.

## Verified behavior

**24 focused XCTest functions pass**: eight new image-similarity functions, nine existing guarded preview functions and seven existing desktop preview/cache functions. The final build/test log has no compiler warnings or errors. The selection used the existing `/private/tmp/ebb-preferences-387-build` scratch; no extra build root or worktree was created.

- Real Vision runs on owned PNG/JPEG fixtures. An identical copy has zero distance; resizing and JPEG recompression rank closer than a different synthetic scene. All source bytes remain unchanged.
- Atomically replaced files, leaf symlinks, FIFOs, a multi-frame GIF, missing stamps and oversized candidates become explicit skips. A replaced reference aborts the run. Existing preview tests additionally cover symlink ancestors, same-size/same-second replacements, bounded thumbnails and actual PDF content placement/rotation.
- Malformed paths, conflicting candidate paths, candidate-count and encoded-byte limits fail before any file load. A PDF reference is rejected as outside this still-image analyzer.
- Held progress/read boundaries verify cancellation before reads and after a candidate, rejected concurrent admission, no later reads/result publication, reuse after cancellation and cancellation taking precedence over a late ordinary read failure. Holds signal only after their continuation is installed and remember release, so acceptance does not rely on guessed sleeps.
- The instrumented batch reader observes exactly one reference read plus one read per candidate. The analyzer is released after its owning reference is cleared. This is a scoped ownership check, not a whole-app leak audit.

## Measurements

Host: Mac14,9, Apple M2 Pro, 32 GiB RAM; macOS 26.7.1 (25G241), Xcode 26.6.0. Debug XCTest run, Vision revision 2. Fixture: 640×480 synthetic scene, identical PNG copies of 20,481 encoded bytes each. All cases ran sequentially in the same test process; filesystem/model caches are not controlled. Each duration includes guarded loading, feature extraction, comparison and sorting.

| Candidates + one reference | Elapsed | Process peak RSS after |
| --- | ---: | ---: |
| 8 + 1 | 0.114 s | 89,653,248 bytes |
| 64 + 1 | 0.515 s | 115,785,728 bytes |
| 256 + 1 | 2.090 s | 115,785,728 bytes |

`getrusage(RUSAGE_SELF).ru_maxrss` measures the **entire test process's historical peak**, not analyzer allocations or currently live bytes. The unchanged peak in the last row does not prove absence of leaks. This is one recorded run, not a percentile, a cold-start benchmark or a realistic photo-library throughput claim. The same-run four-candidate variant comparison took 0.044434 seconds; distances were identical 0, resized 0.55441374, compressed 0.60690606 and unrelated 1.0500892. No acceptance threshold is inferred from these four images. [Raw measurements and scope](native-image-similarity.json).

## Explicit limits and next work

The analyzer accepts already observed file requests. It does not discover/admit a folder, retain root/parent catalog provenance, hydrate placeholders, compare PDFs, group a library, assign keepers or generate removal targets. Cancellation is cooperative between image steps, not mid-Vision-request interruption. Revision 1, a diverse real-image corpus, cold-start/cancellation latency, Instruments memory checks and foreground UI/frame pacing remain unverified.

The next implementation is a separately bounded, engine-owned candidate inventory that includes sub-1-MiB images, followed by source-bound search ownership and native comparison UI. Existing exact folder search aggregates small files and must not be relabelled as comprehensive visual discovery. [Delivery contract](../NATIVE-IMAGE-SIMILARITY.md).

No user files, installed apps, real packages or settings were mutated. Test fixtures were created in owned temporary directories and removed by test cleanup. Existing comparison bundles were not rebuilt or touched. The one current Swift scratch is retained for subsequent work; this pass introduced no duplicate build artifacts to remove.
