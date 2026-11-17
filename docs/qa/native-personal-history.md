# Per-app recent-document history — native acceptance

November 17, 2026. Prepared **0.8.147 /393**, following source checkpoint `89b0b25`. Native compilation, Darwin regressions, owned-helper integration and scoped live GUI acceptance now pass. All seven parent workstreams remain open.

## Native follow-up

Forty-one focused native test functions pass. Eight mounted component states cover Files at 610/781 × 704 points, Kept at 704 × 470 and content-sized review details at 420 points, in both appearances. Selection retains the actual outline object and viewport frame; all three history rows fit the normal inspector, readable labels fit their native cells, and the footer updates without moving. Rendered-text checks verify the kept reason and review effect. Images are retained under `images/personal-history`.

This caught a real presentation omission: Kept details used the friendly title but `AppKeptFileCell` still displayed the raw filename. A new regression failed before the fix and passes afterward, including cell reuse and the full accessibility path. The cell now uses the same `InspectedAppFilePresentation` as its detail. The first layout harness had inconsistent native/SwiftUI appearance and attempted to recognize a phrase across two OCR line observations; the fixture was corrected without changing production theme or relaxing geometry checks.

All **30 Go packages** pass on macOS. The full affected `internal/apps`, `internal/clean`, `internal/app` and `internal/server` suites pass with race detection, including the Darwin measured-history proof test. The initial broad run exposed a test-fixture teardown race: `TestStopScanRoute` removed its temporary home while a cancelled scan could still publish. The shared server fixture now closes HTTP and awaits `App.BeginShutdown()` before temporary-home cleanup. The stop-route test passes **50 race-enabled repetitions**; production shutdown behavior is unchanged.

The exact 393 helper passes `scripts/native-app-inspection-smoke.py`. It discovers all three exact list formats without a disk scan, rejects parent directories/documents/global and helper lists, rejects a changed list after review, moves only the selected three lists to owned Trash and restores their exact bytes. App bundle, document and unrelated-list bytes remain intact. Saved review, removal and undo receipts retain the personal-history relationship. Existing native-host/container/signature/shared-data/stale-proof checks also pass. Ten tiny-fixture inspections took 24.895–31.414ms; this is integration timing, not a large-library performance benchmark.

## Live acceptance

A separate393 bundle identity and `EBB_HOME` contained only generated fixtures. The shipping executable/helper were used; no user document or installed application was selected.

- Apps opens with all three history records unchecked. The dedicated history shortcut selects those records and keeps the app; the ordinary app/data shortcut clears history selection.
- Individual SFL3 selection creates a one-item review. Details visibly explains that documents stay in place; Escape returns to the same review. Review acknowledgement gates execution.
- Live Move to Trash produces the readable Personal history result. Removed files retains that relationship; Put back reports Restored. All fixture bytes match their original SHA-256 values afterward.
- Adding a second owned app with the same bundle ID causes catalogue refresh to keep all three histories. The Kept list and detail show the same readable labels and explain the shared ownership. Tab → Tab → Down changes the selected record and detail. AX clicks on the native row/cell did not change selection, so pointer acceptance is not inferred from keyboard success.
- The isolated app was quit and its process exit checked before fixture cleanup.

Package signatures pass. All **595 prior artifacts in 119 comparison apps** retain their hashes.393 is a new prepared bundle; the normal install target is unchanged. The completed Swift scratch, Go cache, duplicate render scratch and isolated GUI fixture were removed after validation (about 1.8 GiB allocated); comparison bundles and checked-in evidence remain. Full frame pacing, broader design/focus refinement, whole-app memory/leak behavior and complete Pearcleaner/Mole parity remain open.

## Earlier source-only checkpoint (historical)

The following Linux/source evidence preceded native validation. Its native memory-limit failure was a limitation of that audit harness, not a requirement to block ordinary owned-fixture product development. This follow-up does not claim those unsupported bounds were enforced or constitute a full security audit.

## Implemented in source

The selected-app discovery now checks only immediate `.sfl2`, `.sfl3` and `.sfl4` files under the configured home's `Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments`. The filename must match the complete selected bundle identifier, ignoring case. App-name guesses, identifier prefixes, embedded-helper identifiers, global lists, the containing directory and unknown formats are excluded. No shared-file-list archive or referenced document is opened by this adapter.

The adapter reuses bounded directory traversal, discovery/result limits, cancellation, catalogue sharing and the existing private review/measurement lifecycle. Matching directories, links and multiply linked files are rejected with an incomplete-check issue. Duplicate installed app identities and incomplete catalogues retain their existing protection. Absent-app observations are historical and kept. This adds no general disk-scan/orphan rule.

Native source separates these records into **Personal history**, with readable list labels and exact paths still available. Initial selections, ordinary app/data shortcuts and cache shortcuts exclude history. A separate explicit history shortcut and individual selection remain available when the backend permits review. The explanation distinguishes saved shortcuts from documents and warns that the app or macOS can recreate the list. Review details explain the effect; recorded results/history retain the typed relationship. Files and Kept share the same presentation model.

This advances the per-app history gap in the [discovery contract](../NATIVE-APP-DISCOVERY.md). The pinned [Mole source, lines 1667–1684](https://github.com/tw93/Mole/blob/ee7be609c70a568d7bc386b1442963f47c6a33ed/lib/core/app_protection.sh#L1667) was reread for its exact path/format scope. No reference implementation was executed or copied into ebb. Embedded identities, helper plists and the other reference gaps remain separate work.

## Evidence and limitations

Five focused Linux functions pass normally and with `-race`: three new discovery/matching functions and two existing operation-context functions, now including the new relation. Fixtures cover supported formats, prefix/sibling/global-list rejection, duplicate identities, incomplete catalogues, symlinks, hard links and directories. The operation-context test verifies receipt persistence, exact fixture-byte restoration and refusal to overwrite a newer file. That test exercises the generic operation pipeline; it is **not** an integrated recent-history discovery → native review → Trash/Undo acceptance test.

The complete `internal/apps` and `internal/clean` race run did **not** pass on Linux. A disposable snapshot of baseline `b7b1ebe` produced the same 13 top-level failures. They include unavailable native container provenance, existing app-inventory assumptions, Unicode normalization and sandbox-path fixtures reaching the scan-device guard. The apps run stops at an existing container test panic, so the full run provides no complete suite coverage or blanket no-regression claim. Exact failure names are retained in [the record](native-personal-history.json). No production safeguard was relaxed to make the Linux run pass.

The local macOS isolation attempt stopped before target execution because setting its memory limit failed. Its unused 2 GiB sparse volume was detached and its 10,489,856 allocated bytes removed. Tests instead ran in the already-installed Linux/arm64 Go image with no network, read-only sources/modules/root filesystem, an empty environment, a non-root dummy user, dropped capabilities and bounded CPU/memory/process/file/disk/time. Scratch and baseline copies disappeared with each owned container. The initial container had a non-executable scratch mount; the next exposed the product's intentional root refusal. Those harness settings were corrected, without changing production behavior.

## Remaining scope

The scoped native history gates above are complete; this does not complete broader discovery or the parent UI/UX program. Embedded identities, plugin/managed-app policies, other reference gaps, broader pointer/accessibility acceptance and instrumented performance remain tracked in [the remaining-work index](../NATIVE-REMAINING.md). No absence of vulnerabilities or leaks is inferred from these checks.
