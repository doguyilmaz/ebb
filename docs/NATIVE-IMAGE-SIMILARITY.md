# Similar-image discovery delivery contract

November 17, 2026. This extends Duplicates with visual comparison without changing exact-content matching or granting deletion authority. The runtime analysis, engine-owned candidate inventory, private service jobs and Swift client are implemented. Native source ownership and bounded batching are now wired into the application store. The user-facing Similar images workspace is implemented; its scoped verification is recorded in [workspace evidence](qa/native-image-ui.md). Broader end-to-end UI and accuracy acceptance remain open. The seven-stream scope in `NATIVE-REMAINING.md` remains unchanged.

## Implemented boundary

`ImageSimilarityAnalyzer` compares one reference against at most 512 candidates and 512 MiB of admitted encoded content, including the reference. It uses the existing guarded `DuplicatePreviewLoader` and 768-pixel thumbnails. That reader binds the regular file's recorded identity, refuses symlinks/dataless content, bounds encoded reads to 32 MiB and checks identity again after reading. ImageIO's existing source-pixel limit remains. Analysis rejects multi-image/frame sources rather than silently treating their first frame as the entire document.

One actor owns one run. The reference is decoded/extracted once per run; candidates are processed sequentially. The analyzer retains one reference feature print and the current candidate, then returns only requests, distances and explicit skip reasons. It has no persistent bitmap/feature cache, directory enumeration, result serialization, groups, keepers, cleanup selection or file mutation.

Vision revision 2 is selected on macOS 14 and later, revision 1 on earlier supported systems. Every observation in a report uses the same revision and `.scaleFit` policy, after ImageIO applies image orientation. Distances are meaningful only under that model/input policy. They are not confidence percentages or evidence that files have equal contents. Apple describes the feature-print comparison in [Analyzing image similarity with feature print](https://developer.apple.com/documentation/vision/analyzing-image-similarity-with-feature-print) and [VNFeaturePrintObservation](https://developer.apple.com/documentation/vision/vnfeatureprintobservation).

Conflicting paths, malformed observations and batch limits fail before reads. A changed/unreadable reference aborts the run. Candidate failures are retained as skips; they cannot silently turn an incomplete search into a complete match set. Cancellation is checked between reads/native analysis steps and before publication, including after ordinary read errors. It does not interrupt a synchronous Vision call midway. Concurrent admission fails explicitly; cancelled/failed work releases the owner.

The request's file stamp supports guarded reading; it does **not** establish that a path belongs to an admitted search location. Discovery provenance is a separate required integration boundary.

## Implemented metadata inventory

`dupes.InspectImageCandidates` uses the bounded native private walker and retains individual entries, including tiny, empty and zero-allocation files. The retention option belongs to `InspectionPolicy`; ordinary scans and exact-duplicate inventories keep their existing aggregation behavior. Discovery retains at most 500,000 entries /64 MiB of names, and the result charges at most 20,000 image paths including skips. Exceeding either limit fails instead of silently returning the first subset. Shared/hardlinked images remain visual candidates without any reclaimable-byte assertion.

The catalog captures root/parent `InspectionLocation` provenance and fresh regular-file stamps, then revalidates before publication. It exposes copied display metadata and owner-only per-image revalidation; JSON cannot recreate the owner. App-owned, hidden and synced subtrees remain excluded. Empty, oversized, unavailable and changed observations have explicit skip reasons; non-image entry counts, incomplete directory counts and discovery problems remain visible in the report. A filename extension is only a candidate filter: actual format/frame validation happens in the native decoder, not during metadata enumeration.

Metadata discovery is deliberately separate from content work: catalogs may exceed one 512-image /512-MiB analysis batch. No image bytes are read during discovery. The native search owner partitions candidates by both runtime limits and the helper’s JSON body limit, counts the reference in each budget, retains cancellation/progress across batches and merges ordered results only after every admitted batch and final metadata check settles. Files larger than the current 32-MiB decoder limit remain explicit skips. See the [inventory evidence and measurements](qa/native-image-candidates.md).

## Implemented private service and Swift client

`image-candidate-catalog-v1` advertises the separate local-bearer-only `/duplicates/images` job. Discovery owns the global work lease, cancellation-before-start tombstones, shutdown draining and a fresh 15-minute result lifetime. Retention is bounded to three ready catalogs /128 MiB combined, with a 64-MiB per-catalog ceiling; expiry/cancellation/shutdown release the live inventory. Private progress never enters shared SSE. Status polling returns counts, not the entire inventory.

`/entries` copies at most 256 items from each independently sorted candidate/skip list. Totals and offsets are explicit. `/check` accepts up to 513 unique admitted paths and 512 MiB, revalidates root/parent/file provenance, and rejects retired owners or changed files before publishing. This is point-in-time metadata evidence, not permission to remove files. Exact-copy review cannot use this job ID. The typed Swift client keeps paths in POST bodies and preserves 409/410 errors. An owned-helper test retrieves 300 real small PNGs over three pages, checks three admitted files before/after native Vision, rejects a changed file and retires the catalog. [Evidence and limits](qa/native-image-catalog-service.md).

## Implemented native search ownership and batching

`ImageSearch` captures the originating client, retires previous jobs before replacement, waits for native work to drain, and rejects late progress/results with a revision token. It preserves the previous display only for the same source, folder and reference; cancellation/failure does not turn it into a fresh result. Expiry remains explicit. `EbbStore` negotiates the capability, prevents overlapping app work, routes Stop to the visual job, and clears/drains it on connection replacement and shutdown. Exact-copy search/review remains separate.

`ImageCatalogComparison` is an actor outside the main UI owner. It validates IDs, roots, dates, page offsets/counts, summary identity, path uniqueness/scope and encoded-byte totals. Content batches obey three limits: 512 candidate images, 512 MiB including the reference, and the helper’s 1-MiB JSON request cap including path escaping. Every batch receives live pre/post checks. A final metadata sweep for multi-batch runs catches an early file changing during later analysis; it does not decode the images again. Reference and revision identity remain consistent across the merged ranked result. Catalog skips and decoder skips remain distinct, and completion time is separate from discovery time.

Native presentation updates are limited to ten per second within a phase; phase changes and completion are immediate. This uses monotonic timestamp checks without delayed tasks, so no queued progress can outlive a cancelled source. The controller/result types grant no exact-copy removal authority. [Verification, regression and measurements](qa/native-image-search-owner.md).

The Duplicates screen exposes this integration through its Similar images mode. The current reference must be one of the admitted images inside the chosen folder. An external reference requires a separate owned source; do not bypass provenance with a picker path. Placeholder/provider/mount admission remains under the existing storage guards and still needs real-provider acceptance.

## Native comparison experience

- Implemented: explicit Similar images choice alongside Exact copies, with native folder/reference selection and current work in a stable reserved area. Preserve the previous result until replacement succeeds and cancel work on owner/source changes.
- Implemented: a virtualized ranked native list with side-by-side image inspection and size/date/path details. A short explanation distinguishes visually close images from exact copies. Use an explicit empty/error/partial outcome and accessible progress, not a fabricated similarity percentage.
- Preserved: exact groups/keepers and their existing reviewed Trash/Undo workflow. Visual resemblance alone must not enable automatic cleanup or inherit exact-copy keeper controls.
- Paired geometry, same-context recheck, expansion/restoration, both appearances and900–1292-point widths pass component checks. Foreground behavior and physical frame pacing require the separately recorded acceptance gates; component checks alone do not close them.

## Remaining evidence gates

Owned fixtures verify compressed/resized variants and one unrelated scene, not real-library accuracy. Before defining a useful cutoff or claiming discovery quality, evaluate a varied approved corpus: near-identical edits, crops, rotations, screenshots, bursts, unrelated but semantically similar scenes and supported format/orientation/color variants. Record false positives/negatives and avoid equating semantic similarity with duplicates.

Measure candidate-enumeration cost, cold/warm Vision latency, cancellation latency, memory lifetime and large-result presentation. Verify revision 1 separately. PDF similarity, original-resolution image inspection, full-library grouping and a multi-reference feature cache remain separate work; this reference-versus-batch analyzer does not implement them. See [the focused runtime evidence](qa/native-image-similarity.md).
