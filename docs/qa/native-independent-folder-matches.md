# Independent folder content matching and result ownership

Source `dd7d9dcbd2de214f25f0c1647d35b4c4e06c2eab`. This connects the [private inventory foundation](native-independent-folder-inventory.md) to exact content matching and an owned API search. It is **not yet connected to the native picker/compare/removal workflow or packaged**. Prepared 0.8.86 /332 remains the latest comparison application; the full product goal stays open.

## Content and location evidence

The existing size → end samples → whole-file SHA-256 pipeline now accepts a private reader. The ordinary saved-scan path still uses its existing reader. The independent reader records native parent provenance and checks it before and after each content read. Resolved parents must remain at the corresponding location below the chosen root, on the same device. Every returned copy has a stable regular-file stamp; new hardlinks are rejected. Matched parent proofs and copy stamps are checked again before publishing the report.

Immutable parent proofs are shared within one search, bounded to a 64 MiB retained estimate. Native filesystem I/O runs outside the cache mutex. Cancellation or exhausted proof quota returns no result. The final owner retains matched copies, matched-parent proofs and the root proof; it releases the large discovery tree. These checks detect the tested changes; they are not an atomic filesystem snapshot or a claim that arbitrary concurrent filesystem mutation is impossible.

`FolderMatches.Snapshot` deep-copies its report, including file stamps. Its private proof fields cannot be recovered from client JSON. `RevalidateSelection` checks one keeper per selected group and all copies in those groups; unrelated group content is not pulled into review. The report uses `owned-folder-v1`, which the existing saved-scan duplicate-removal planner deliberately rejects. This marker is **not removal authorization**.

## API and lifetime contract

macOS advertises `independent-folder-duplicates-v1` as a search/report capability. Local-owner endpoints are:

- `POST /api/v1/duplicates/folders`: client-generated 32-character lowercase hexadecimal ID, absolute folder, optional minimum size and an eligible reference file inside that folder. Returns 202 after admission.
- `GET /api/v1/duplicates/folders/{id}`: independent discovery and content progress, discovery summary, terminal state and a copied result. `?wait=1` waits for worker completion. Unknown/elapsed contexts return 410.
- `DELETE /api/v1/duplicates/folders/{id}`: cancels/drains a running job or retires a ready result. A bounded cancellation tombstone prevents a late start with that ID from occupying the worker.

Paired clients cannot access these private contexts; no path, result or progress is broadcast through the shared SSE stream. The same heavy-operation lease excludes concurrent scan/cleanup workers. Neither `last.json` nor `duplicates.json` is loaded or replaced by this search. Existing saved results remain available separately.

Result lifetime is 15 minutes **after completion**, not after starting discovery. Retention is at most three live results, 128 MiB estimated per result and 256 MiB total, with at most eight metadata entries and 64 cancellation tombstones. Expiry, explicit cancellation and shutdown retire proof ownership and timers. Shutdown also waits for the worker's completion callback. These are bounded ownership/lifecycle checks, not whole-process leak certification.

## Verification

The final production source passed seven package suites (`dupes`, `app`, `api`, `clean`, `server`, `walk`, `tree`): 392 top-level tests, 536 passes including subtests, no failures; two optional native benchmark tests skipped. TypeScript API generation passed its consistency test. Final `go vet` passed for the five directly affected packages.

Focused race checks passed for `dupes`, `app` and `server`. An additional digest-boundary test, added after the full suite, passed under race at zero/one byte, either side of 64 KiB and 128 KiB, and 1 MiB. An expanded cancellation matrix also passed under race after the full suite: cancellation and shutdown before content starts and immediately after the final hash; no result is published and shutdown waits for callback completion.

Fixtures additionally verify same-end/different-middle rejection; same-inode content edits with restored mtime; nested ancestry replacement while leaf stamps remain identical; reference matching; new hardlinks; proof quotas; mutable report isolation; JSON unable to manufacture provenance; unselected group isolation; independent search without a disk scan; unchanged persisted duplicate results; cache eviction/expiry; pre-start cancellation and terminal retirement. HTTP tests cover local versus paired access, capability discovery, request errors, reference identity, cancellation, lack of shared events and unchanged authored files. No real-user cleanup was performed.

## Measured allocation cost

A warm fixture contains sixteen authored 1 MiB files in eight exact pairs. Each mode ran five iterations, repeated three times, on Apple M2 Pro with `GOMAXPROCS=2`. Discovery and GUI work are excluded. Raw samples and log hashes are retained in [the evidence record](native-independent-folder-matches.json).

Initial native-proof matching allocated roughly 35.8 MB/op, versus 33.6 MB/op for the existing reader. Inspection showed that even the sampling pass allocated a 1 MiB buffer for each file while using only 64 KiB at a time. Both end samples now reuse a 64 KiB buffer; full-file reads retain their 1 MiB streaming buffer. All stamp/content checks remain. Allocations fell to roughly 20.0 MB/op for native-proof matching and 17.9 MB/op for the existing reader. The result's retained estimate is 32,495 bytes for this fixture.

Native-proof matching still costs more than the existing reader. Initial timing samples were about 17.8–18.8 ms/op versus 7.7–9.5 ms/op; after the allocation change, native-proof samples were 15.0, 15.6 and 28.8 ms/op, while existing-reader samples were 6.2–6.9 ms/op. The outlier prevents a clean speedup claim. These samples are not cold-disk throughput, large-library scaling, physical UI smoothness, RSS or leak measurements.

## Remaining implementation

1. Bind a private duplicate selection to the live ID/result time and exact keeper choices. Derive extra-copy targets inside the engine; recheck owner lifetime, every keeper/target and ancestry at review and execution. Preserve approval, Trash/undo and no changes to unselected files. Do not convert this display report to a legacy scan-based plan or persist the private tree.
2. Connect native folder/file intake independently of `status.last.root`; retain existing saved-scan mode, previews and group/match views. Present discovery versus content phases, actual coverage, cancellation, expired contexts and reconnect/replacement behavior without layout shifts. A copied GET response alone is never a live review capability.
3. Verify the native pick → search → compare → exact review → discard journey and authored-fixture Trash/undo integration. Then package a new comparison build. No new Swift build or `.app` was produced here; all 350 historical distribution files in the retained manifest were hash-checked unchanged.
4. Continue small-file inventory below 1 MiB, references outside the chosen folder, image similarity/semantic PDF work, optional cloud/external-provider handling and the broader premium UI/UX/reference coverage/performance requirements. Current local provenance exclusions do not complete optional-storage support.

All content benchmarks and tests use automatically removed temporary fixtures. Small logs remain for evidence; no new large Swift scratch or web dependency tree was created.
