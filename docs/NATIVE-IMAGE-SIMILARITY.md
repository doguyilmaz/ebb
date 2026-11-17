# Similar-image discovery delivery contract

November 17, 2026. This extends Duplicates with visual comparison without changing exact-content matching or granting deletion authority. The runtime analysis foundation is implemented; candidate discovery, user-facing search and acceptance are still open. The seven-stream scope in `NATIVE-REMAINING.md` remains unchanged.

## Implemented boundary

`ImageSimilarityAnalyzer` compares one reference against at most 512 candidates and 512 MiB of admitted encoded content, including the reference. It uses the existing guarded `DuplicatePreviewLoader` and 768-pixel thumbnails. That reader binds the regular file's recorded identity, refuses symlinks/dataless content, bounds encoded reads to 32 MiB and checks identity again after reading. ImageIO's existing source-pixel limit remains. Analysis rejects multi-image/frame sources rather than silently treating their first frame as the entire document.

One actor owns one run. The reference is decoded/extracted once per run; candidates are processed sequentially. The analyzer retains one reference feature print and the current candidate, then returns only requests, distances and explicit skip reasons. It has no persistent bitmap/feature cache, directory enumeration, result serialization, groups, keepers, cleanup selection or file mutation.

Vision revision 2 is selected on macOS 14 and later, revision 1 on earlier supported systems. Every observation in a report uses the same revision and `.scaleFit` policy, after ImageIO applies image orientation. Distances are meaningful only under that model/input policy. They are not confidence percentages or evidence that files have equal contents. Apple describes the feature-print comparison in [Analyzing image similarity with feature print](https://developer.apple.com/documentation/vision/analyzing-image-similarity-with-feature-print) and [VNFeaturePrintObservation](https://developer.apple.com/documentation/vision/vnfeatureprintobservation).

Conflicting paths, malformed observations and batch limits fail before reads. A changed/unreadable reference aborts the run. Candidate failures are retained as skips; they cannot silently turn an incomplete search into a complete match set. Cancellation is checked between reads/native analysis steps and before publication, including after ordinary read errors. It does not interrupt a synchronous Vision call midway. Concurrent admission fails explicitly; cancelled/failed work releases the owner.

The request's file stamp supports guarded reading; it does **not** establish that a path belongs to an admitted search location. Discovery provenance is a separate required integration boundary.

## Next implementation: owned image inventory

- Add a separate private inventory for still-image candidates, including files below 1 MiB. The existing `InspectFolder`/`FolderInventory.Find` path aggregates smaller files and cannot truthfully claim to cover photographs merely by filtering existing duplicate results.
- Reuse native `walk.InspectWithPolicy` with an explicit individual-file threshold and measured entry/name budgets. Preserve excluded app-owned/hidden/synced directories, incomplete boundaries and fail-without-partial-results behavior. Keep ordinary scan and exact-search defaults unchanged.
- Bind the selected root and each candidate parent using engine-owned `InspectionLocation` evidence; retain fresh file stamps and revalidate ancestry. Caller JSON, filename matches and picker paths cannot manufacture ownership. The Swift preview reader remains a second file-content guard, not a replacement for this catalog contract.
- Publish a bounded, cancellable search owner with source identity, inventory time, counts, skips/incomplete reasons and expiry. Reject excessive work with an actionable smaller-scope outcome; never silently take the first 512 files. Reuse the existing exclusive-work and source-connection lifecycle where appropriate.
- Keep placeholders, custom cloud locations, offline providers and external/mount admission under their explicit storage workflow. Do not relax existing location guards or download content merely to populate candidates.

## Native comparison experience

- Add an explicit visual-search choice alongside exact copies. Choose a reference and a location; show the selected scope and current work in a stable reserved area. Preserve the previous result until replacement succeeds and cancel work on owner/source changes.
- Present ranked visual candidates with side-by-side image inspection and useful size/date/path differences. A short explanation distinguishes visually close images from exact copies. Use an explicit empty/error/partial outcome and accessible progress, not a fabricated similarity percentage.
- Keep exact groups/keepers and their existing reviewed Trash/Undo workflow intact. Visual resemblance alone must not enable automatic cleanup or inherit exact-copy keeper controls.
- Preserve paired preview geometry across loading, skips, selection, expansion and refresh; verify first-paint behavior in a foreground window, keyboard/pointer handling, overflow, small/large widths, both appearances and physical frame pacing.

## Remaining evidence gates

Owned fixtures verify compressed/resized variants and one unrelated scene, not real-library accuracy. Before defining a useful cutoff or claiming discovery quality, evaluate a varied approved corpus: near-identical edits, crops, rotations, screenshots, bursts, unrelated but semantically similar scenes and supported format/orientation/color variants. Record false positives/negatives and avoid equating semantic similarity with duplicates.

Measure candidate-enumeration cost, cold/warm Vision latency, cancellation latency, memory lifetime and large-result presentation. Verify revision 1 separately. PDF similarity, original-resolution image inspection, full-library grouping and a multi-reference feature cache remain separate work; this reference-versus-batch analyzer does not implement them. See [the focused runtime evidence](qa/native-image-similarity.md).
