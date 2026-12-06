# Native visual-search ownership and bounded comparison

November 17, 2026. Source-only progress after `4bdfee3`; the comparison app remains **0.8.142 /388**. This implements the native runtime/store flow, not its user-facing screen. All seven workstreams remain open. [Machine-readable evidence](native-image-search-owner.json).

## Behavior

`ImageSearch` captures its original client and search ID. Replacement waits for retirement and native work to drain; revision checks reject late acknowledgements, progress and results. Failed retirement remains visible and retryable. Previous display data survives failure/cancellation only when source, folder and reference still match. Connection changes clear it. Expiry remains explicit.

`EbbStore` checks the new capability, gates overlapping app work, sends Stop to the visual owner, and drains it during reconnection/shutdown. Known `/private/tmp`/`/tmp` reference spelling is normalized to the chosen root. Missing capability and out-of-scope references cannot fall back to exact-copy search. Exact-copy review/removal stays separate.

`ImageCatalogComparison` validates paginated IDs, root/time/expiry, offsets, totals, unique scoped paths and encoded-byte sums. It partitions the entire admitted inventory under three independent limits: 512 candidate images, 512 MiB including the reference, and the helper's 1-MiB JSON body limit including escaped paths. Each batch receives current provenance checks before and after native analysis. Multi-batch runs perform a final metadata sweep before publishing; no extra image decoding is required for that sweep. Results retain catalog skips separately from decoder skips and carry completion time separately from discovery time.

The comparison actor performs content work outside the main UI owner. Main-actor presentation coalesces within-phase progress to ten updates per second; phase changes and completion are immediate, with no queued timer/task. Cancellation and errors bypass that progress gate. The implementation retains the macOS 12 deployment target; throttling uses monotonic uptime rather than the newer Clock API.

## Reproduced defect and verification

The new regression `testEarlierBatchMutationDuringLaterAnalysisPreventsFinalPublication` first failed: a file checked in the first batch could change during later analysis and still be included in the final result. The final metadata sweep corrects that gap; the same test passes. These remain point-in-time checks, not an atomic snapshot or guarantee against subsequent external changes.

- **45 focused native functions passed**, including 20 new pipeline/controller/store/progress functions and existing exact-folder, transport, startup and reconnect functions. The checked-in JSON lists each function. Final selection: `ImageCatalogComparisonTests|ImageSearchTests|ImageSearchStoreTests|ImageSearchProgressGateTests|FolderDuplicateSearchTests|FolderDuplicateStoreTests|ImageCatalogClientTests|EngineReconnectTests|ConnectionStartupTests`.
- The 1,100-image metadata fixture yields 512/512/75 comparison batches without truncation. Thirty-four 32-MiB observations produce 15/15/3 candidate batches with the reference included in every byte budget. A 330-image fixture with escaped long paths verifies actual encoded check requests remain below1MiB. Those controlled tests inject analysis; they do not pretend to decode sparse/fictional files.
- Fault cases cover incomplete/foreign/repeated/out-of-scope metadata, changed pre/post/final checks, expiry, an absent reference, concurrent admission, cancellation winning over a late transport error, and owner reuse after cancellation.
- Controller/store checks cover late start and analysis responses, changed clients, failed retirement across repeated replacements, preserved previous results, reference changes, Stop draining, capability gating, no global scan/exact-search fallback, and weak controller release while a response is held.
- A synthetic 1,000-callback/one-second progress stream produces ten within-phase updates while preserving immediate phase changes and completion. This is callback coalescing evidence, not measured frame pacing.
- The owned real-helper test discovers **600 actual PNGs** plus an empty PNG, loads five display pages, and compares all599 candidates against the reference using native Vision across bounded batches. It verifies the ranked set, explicit empty skip, unchanged bytes of all600 images, changed-file rejection, retirement and no global scan. The native comparison owner is released while its result remains available. The helper and fixture exit and are removed.

Final warm fixture measurement: **5.556 seconds** for the full paginated comparison pipeline, including provenance checks and the final sweep;20,481 encoded bytes per identical synthetic image, Vision revision2. The XCTest process peak resident size was65,880,064 bytes before and107,151,360 bytes after. These are process high-water marks, not retained allocations, a leak profile or production photo-library accuracy. The earlier direct comparison warms Vision before the measured pipeline.

Two build-time issues were corrected during implementation: a test metric variable collided with an existing name, and Clock availability did not match the macOS 12 product target. The final build/tests pass. Existing unrelated weak-variable warnings remain. No Go behavior changed in this step; the real helper uses the previously verified service implementation.

## Still open

The native flow is ready for its explicit visual-search mode, folder/reference chooser and ranked comparison screen. It is not yet reachable from the visible Duplicates UI. Preview loading/selection, stable geometry, keyboard/pointer/first-paint acceptance and physical frame pacing still need verification. Prior results may remain display data after retirement; fresh content access must retain the guarded source/preview checks rather than manufacture authority from a displayed path.

The current reference must belong to the selected admitted folder. External-reference ownership, varied real-photo accuracy, useful similarity thresholds, PDF similarity, real-provider/disconnection journeys, full memory profiling and Vision revision1 runtime remain open. Visual resemblance grants no cleanup authority. No new comparison .app is packaged for this unexposed step; existing bundles are preserved and the one Swift scratch is reused.
