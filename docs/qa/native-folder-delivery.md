# Independent-folder native delivery

Source checkpoints: `c15fe27` (sandbox parent resolution), `f478982` (Apps cancellation ownership and real-helper native integration). Candidate 0.8.87 /333 passed real-helper and visible native cleanup/recovery verification. Final presentation source `dabafee` is packaged and live-verified as **0.8.88 /334**. Both prepared applications are retained.

## Correctness changes

- Native folder discovery and exact duplicate results remain independent of the saved disk scan. The actual native store, HTTP client, image/PDF preview loader, plan review, execution and Undo were exercised together.
- The real-helper test exposed a `/tmp` versus `/private/tmp` false refusal. A separate executor regression also proved that a sandbox-local parent link could reach an outside file when the allowed scan roots included it. Execution now resolves both home and target parent before checking containment. Leaf links remain links being removed; Empty Trash resolves its directory target because that operation enters it.
- Six new executor tests cover both directions of home aliasing, escaping parent links, prefix siblings, leaf-link removal without following its target, and an outside-pointing Trash link. The two reproduced failures pass with the fix.
- Rapid Apps selections now retain the actual server inspection owner until its cancellation is acknowledged. A successful HTTP response alone does not retire ownership: it must identify that job and have a terminal cancellation state. Missing-app presentation follows the current selection separately.

## Verification

- Complete Go suite: 29 tested packages passed. Race suites for clean, dupes and app passed.
- Complete Swift package: 610 XCTest functions executed, three optional integrations skipped, zero failures; all 235 Swift Testing functions passed. Thus 842 functions passed in the broad run. The updated optional folder test was rebuilt separately and exercised against its required real helper.
- Folder integration: real PNG and two-page PDF, independent folder inventory, two exact groups, per-file keeper selection, guarded native previews and page navigation, mandatory approval, two successful Trash operations, byte-for-byte restoration, reference-file search, no global scan, and cancellation retirement all passed. The initial test expected GET to return 410 immediately after cancellation; the implemented contract retains a result-free `cancelled` state. The corrected check verifies that state, absent results, and a 410 refusal when the retired owner tries to create a new review.
- Missing-app integration: actual FSEvents owner, foreground handoff, empty initial removal selection, reviewed data-only Trash/Undo and explicit stop passed against the same helper. Both runners terminated their owned processes and removed their temporary fixtures.
- All destructive test operations were confined to generated sandbox fixtures. No user document or installed app was removed.

## Packaged and visible verification

- The exact 333 packaged helper passed the native folder integration. Strict deep signatures passed for both prepared candidates and their isolated QA copies. Sixty prior app bundles remained byte-identical after preparing 334. The normal application, installed service and existing Preview process were not replaced or restarted.
- Live 333: chose a newly authored folder with the native panel; found two groups/four copies while the saved disk scan stayed at 356 files and 10:17:53. Explicitly kept both Originals, loaded PNG and three-page PDF previews, changed one PDF page independently, enlarged comparison within the workspace and returned with Escape. Review listed only two Copies targets. Execution reported two done/zero failed; stale-result review actions disabled. Removed files → Put back restored both, and all four file hashes plus the two original media fixture hashes matched.
- Live 333 also exposed a genuine accessibility issue: a visually hidden PDF warning still appeared to assistive tools. In 334 the warning element exists only on invalid input while its space stays reserved. Valid page 1 exposes no error, invalid page 9 correctly exposes it for a three-page document, and returning to page 2 removes it and updates the image. These exact states were verified live.
- Copy rows now show locations relative to the search root, consistent with their preview captions. Full locations remain in tooltips/accessibility help and all copy/reveal/keep/removal identities. Visible cells update without a table reload when only the presentation root changes. Thirty-two related tests passed; all six outline tests passed after the final reused-cell accessibility correction. Final 334 visibly showed the shorter locations.
- QA remains open on 334. The owned four-file test folder was removed only after byte-for-byte restore and open-file checks. Finished build/helper intermediates were removed too: 1,183,862,784 allocated bytes, with all 2,714 repository files unchanged during cleanup and all 61 app bundles retained. Preservation checks are recorded in the evidence JSON.

## Remaining acceptance

 The full premium design, branding, reference parity, cloud/external behavior, similarity matching, whole-app physical performance and leak assessment remain open. This checkpoint does not claim overall design acceptance or a complete security audit.
