# Duplicate mode continuity and live paint investigation

November 16, 2026. Sources `811ed79` (accepted view continuity) and `8dd5052` (separate catalog correction). This advances layout/interaction workstream 2; it does not close whole-app smoothness or the seven parent workstreams.

## Reproduction and change

Native QA capture recovered. Build339 reproduced delayed painting in both broad → reference and reference → broad results: accessibility already reported the right-side controls, while the immediate capture omitted some Review/Keep/Finder/metadata content. A later capture without an intervening UI action showed complete content. Capture timing is not a frame-time measurement.

Removing the comparison's outer rounded clipping mask was tried in diagnostic build344. It was not accepted as a sufficient fix and was reverted; the current source preserves the original rounded clipping. Build344 remains an experimental comparison artifact, not the recommended implementation.

The page also keyed the whole comparison workspace to the broad/reference Boolean. A new native test reproduced replacement of the copies table and scroll view on all four mode changes. The explicit key was removed: the conditional matches sidebar can enter/leave, while the existing native copies viewport resizes to the remaining width. Result-change clearing of keeper choices/previews and explicit comparison enlargement remain intact. No timers, deferred layout workarounds, added animation or content/removal changes were introduced.

## Automated evidence

- Baseline `/tmp/ebb-duplicate-paint-before.log`: four mode changes each failed table and viewport identity checks; the ordinary-refresh continuity case passed.
- Final `/tmp/ebb-duplicate-continuity-verified.log`: **34 XCTest functions passed**, including four mode transitions retaining the same native table/scroll, right-column bounds, broad/reference result correctness, ordinary-refresh position, enlarged comparison, metadata, filters, virtualized outlines and keeper actions.
- An existing expanded-preview test reported a 25-point leading-edge mismatch. The exact failure also reproduced on unmodified production source in `/tmp/ebb-duplicate-refresh-control.log`. Vision's before box included the adjacent SF Symbol (x725.96, width116.07); its after box described only the text (x750.47, width91.57), with the same right edge. The position test now compares the actual painted trailing text edge, retaining its **1-point tolerance**, pixel visibility/top-edge and pane-bound checks. It does not permit more layout movement.

## Additional live source-picker evidence

Build344 contains the 343 bound-source code. In live QA, the fixed location sheet remained stable through selection; a verified mounted-disk metadata capture enabled Scan, and an unverified conventional folder left it disabled. No real disk scan was started. Choose folder dismissed the sheet before presenting NSOpenPanel. Scanning only the owned two-PDF fixture completed, then the owned SampleDisk root was restored through the same native flow. Read-only API inspection confirmed the final saved root had a native `mac1` identity. Six existing owned PNG/PDF fixture files retained byte hashes.

The catalog also exposed a distinct confirmed presentation defect: nonexistent conventional paths (Box, Box Sync, Dropbox, Google Drive, MEGA, OneDrive) appeared as unverified “Folder shortcut” rows. Their lexists checks are false, while the `/tmp` ancestor is a symlink. The native no-follow observation fails before establishing candidate existence, and `storage.discover.add` turns every non-not-exist error into a folder row. Source `8dd5052` corrects this separately: failed observations of guessed conventional paths are catalog issues, not folder rows. Enumerated provider entries retain their independent name evidence and can remain explicitly unverified. No-follow/no-materialization policy is unchanged. A new native symlink-ancestor fixture and injected alias/permission/metadata failures reproduced the defect before the fix; the entire storage package then passed with the race detector.

## Rejected native viewport experiment

Build345 (`0.8.99`) packages the accepted table-continuity change. Live broad → reference rendering was complete in the first post-action capture, but reference → broad still omitted right-side content. Build346 (`0.8.100`) tried an explicitly sized AppKit-hosted comparison viewport, including two passing zero-size/resize and content-owner-release tests, in addition to the 34 existing functions. It still did not reliably eliminate missing right-side controls in the reverse transition. It was **not accepted**: its four production files and two experimental tests were restored/removed, while the committed table-continuity change remains. Diagnostic source is archived at `/tmp/ebb-346-experiment-source.json`; comparison bundles344 and346 remain available but are not recommended checkpoints.

The346 live journey also verified both three-page PDF previews, pane enlargement and Escape restoration. The result-transition captures showed inactive window chrome; selecting a native table row activated the window and produced complete controls. Foreground/background activation and capture behavior therefore need an explicit control before attributing every missing pixel to app layout. This is an unresolved observation, not proof of an app defect or of a complete fix. No frame-time or global performance acceptance is claimed.

After the earlier bound native chooser switched the owned fixture from its `/tmp` path to `/private/tmp`, Storage reported zero removable bytes despite unchanged fixture contents. Rule expansion currently uses the environment's home spelling while lookup uses the scanned tree path; alias-path consistency is a follow-up to reproduce in isolation, not a reason to relax removal guards.

## Accepted checkpoint347

`0.8.101 /347` packages sources811ed79 and8dd5052, with both unsuccessful paint experiments reverted. Release Swift build completed in56.90s; app/helper strict signatures pass. All73 earlier comparison bundles retain the same365 files and hashes, and the six owned PNG/PDF fixture files are unchanged. Native QA347 shows only observed mounted disks for the alias-home fixture; guessed provider folders are absent, incomplete-discovery feedback and Details are present, and Escape dismisses the location UI. No real disk scan/removal was started. Details currently presents alias refusal as generic metadata-unavailable text; better error explanation remains in the backlog.

The seven storage test functions passed with the race detector (`/tmp/ebb-catalog-existence-after.log`); three catalog/selection/bound-scan HTTP functions passed with the race detector (`/tmp/ebb-347-storage-http.log`). The347 packaged helper passed the existing isolated bound-scan smoke journey (`/tmp/ebb-347-bound-smoke.log`), preserving both replacement/original trees and prior results on rejection. Owned helper and test processes terminated. See [package and cleanup evidence](native-build-347.json).
