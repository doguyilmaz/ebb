# Private image-catalog service and Swift transport

November 17, 2026. Source-only integration after prepared **0.8.142 /388**; no new UI/package is claimed. All seven workstreams remain open. Machine-readable results: [native-image-catalog-service.json](native-image-catalog-service.json).

## Change

Separate image jobs own discovery, copied status, paginated display metadata and live location/file provenance. A local bearer is required for every endpoint; paired sessions cannot start/read/check/cancel these catalogs. No personal paths enter shared SSE. Normal disk snapshots and exact-copy search/removal owners remain separate.

Discovery participates in exclusive work and shutdown draining. Cancellation before admission prevents a late request from starting. A completed result has a fresh 15-minute lifetime; explicit cancellation, expiry, cache eviction and shutdown release retained inventory. The cache keeps at most three ready results and 128 MiB combined, with a 64-MiB individual limit. Pages copy at most 256 candidates and 256 skips; status polling only copies summary/progress. Content checks bind up to 513 unique paths /512 MiB to that live owner and reject changed/unowned files. Checks authorize neither equality nor deletion.

The Swift client validates IDs/page/batch bounds before transport, preserves structured expiry/change errors, and sends personal paths in POST bodies. Generated TypeScript declarations are current; no web UI behavior changed.

## Verification

- Six new Go functions cover copied-page isolation, stale-file rejection, independent exact-search ownership, cancellation before/after admission, shutdown waiting for completion callbacks, competing work, cache bounds, timer retirement, failed discovery recovery, byte admission, HTTP authentication, pagination and shared-event exclusion.
- Focused service race tests passed. Full `go test -race ./internal/app ./internal/server ./internal/dupes ./internal/api` passed, then `go test -p 2 ./...` passed all 30 tested packages. This includes generated-type consistency. Existing duplicate-library linker warnings remain.
- Six Swift client functions passed: two new catalog functions and four existing exact-folder transport functions. Malformed IDs, invalid pagination, duplicate paths and over-limit batches never reached the mocked transport.
- `scripts/native-image-catalog-smoke.py` ran one XCTest function against an owned helper, sandbox home and loopback token. It created 300 actual sub-1-MiB PNG files plus one empty PNG; three pages of 128 returned 300 unique candidates and the explicit skip. Three files passed provenance checks; native Vision compared one reference with two identical copies; post-analysis checks matched. All 300 image byte sequences were verified unchanged before the deliberate fixture-only mutation. The changed file returned409, cancelled pages returned410, and no global scan was created. Helper and fixture exited/cleaned up.
- The initial integration run stopped at its fixture-ownership guard: Foundation canonicalized `/private/tmp` to `/tmp`. Both sides now use the same canonicalization, preserving the ownership constraint; the next integration run passed. No product workaround or relaxed source guard was added.

## Limits and next step

This verifies service/transport/native-analysis interoperability, not a user-facing Similar photos workflow. The native controller still needs capability/source capture, response validation, cancellation/draining across replacements, count-and-byte batch planning, progress aggregation and retained previous results. The integration analyzes two comparisons, not all300 images. Real-library accuracy, real providers, large-result performance, complete memory profiling, foreground UI and physical frame pacing remain unverified here. No similarity threshold, automatic grouping, removal authority or PDF similarity was added.

The reusable Swift scratch remains `/private/tmp/ebb-preferences-387-build`. Comparison apps remain unchanged; this foundation intentionally does not produce another packaged checkpoint.
