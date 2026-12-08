# Native build 338: verified scope

November 16, 2026. Prepared **0.8.92 /338** from `05f5605`, including `1606129` and `875a9c4`, on `feat/native-redesign` with no worktree.

## Delivered

- [Map readout and duplicate refresh](native-map-result-continuity.md): fixed native name/location/size feedback for chart modes, and native duplicate-list/scroll continuity on ordinary refresh.
- [Kept-file inspector](native-kept-files-review.md): searchable native locations with separate evidence and located notes, bounded layout and retained Files/Notes viewport.
- [Initial removal selection](native-app-initial-selection.md): name-only/unrecognized associations remain reviewable but unchecked; saved inventory starts with the eligible application bundle only. Explicit choices remain available and backend review/revalidation is unchanged.

## Package and preservation

The release build completed successfully; strict package signature verification passed. Only the closed isolated QA bundle was updated and re-signed. Its sandbox environment and identity were preserved. The normal app and running Preview were not replaced. Exact file sets and SHA-256 hashes for all **64 previous app bundles /320 files** remained unchanged.

Prepared package: `dist/native-refined/Prepared/0.8.92-338/ebb Refined.app`. Machine-readable results: [native-build-338.json](native-build-338.json). This is an ad-hoc local comparison package, not a notarization or App Store submission claim.

## Runtime and safety verification

The real helper from this exact package passed `RemovedAppsIntegrationTests.testNativeWatchInspectionReviewedTrashAndUndoAgainstOwnedHelper` through `scripts/native-absent-store-smoke.py`. An isolated owned home and temporary directory contained authored app/preference fixtures. The test exercised FSEvents ownership, foreground inspection handoff, empty absent-app selection, rejection before approval, reviewed data-only Trash, byte-identical Undo and explicit observation stop. No global scan was created. The fixture was removed after its helper exited. No real application or user file was removed.

Focused native test runs and their boundaries are recorded in the three change reports above. These include native lifetime/keyboard tests, refresh retention, long text and both-appearance geometry. Earlier repeated runs are not summed into a misleading unique-test total.

Live native QA recovered after an earlier control-surface failure. The app was quit, updated and relaunched before checking:

- Columns and its bounded caption; Blocks folder selection and Command-Up parent navigation.
- Fresh ByHost Helper QA inspection, the excluded shared preference location and its read-only searchable explanation panel. The eligible bundle alone was selected in this fixture.
- Selection of a PDF duplicate match, Search again retaining that match, and in-pane comparison enlargement.

The screenshots were observed through native computer control. No whole-app physical frame-time, pointer-hover, VoiceOver or leak certification follows from those observations. The reverse reference/general first-frame painting concern remains open.

## Resource incident and remaining scope

An earlier build attempt was canceled before publishing so the initial-selection refinement could join this package. During that attempt the host reached extreme unrelated load and swap pressure; a brief compiler sample showed optimization work, not enough evidence for a deadlock diagnosis. Unrelated processes were not terminated. The final release compiled successfully in 81.80 seconds; the incident is not used as an application-performance benchmark.

All seven parent workstreams remain in [NATIVE-REMAINING.md](../NATIVE-REMAINING.md). Premium whole-product design, full state-transition/physical-motion review, reference feature parity, similarity discovery, cloud/external policy and distribution readiness are not closed by this checkpoint.
