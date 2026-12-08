# Native similar-image workspace

November 17, 2026. Final prepared checkpoint: **0.8.145 /391**. This document records only observed gates.

Duplicates now exposes Exact copies and Similar images. The existing exact-copy search, grouped/paired inspection, keeper choices and reviewed removal remain in the exact mode. Visual search chooses a local folder and an admitted reference inside it, orders candidates by native Vision resemblance and offers paired inspection. It does not turn that order into a percentage, an exact match or removal authority.

The workspace reserves source controls, status and footer space. Reference and comparison use equal preview/caption geometry. The ranked AppKit table virtualizes its rows; filtering is cached by result/query. Inspection can fill the app pane without changing the window. The bounded existing preview cache and native zoom/pan/fit renderer are reused; logical file size is not labelled recoverable space.

New preview reads require the currently ready catalog and a request identical to its recorded reference/candidate. Checks run before and after guarded native decoding, through the original client. Preview checks are serialized to avoid overlapping the helper work lease. Stop/replacement cancel and drain pending previews before retiring the catalog; a late transport failure cannot override cancellation. Known cached snapshots can remain visible after expiry/stopping; fresh reads require a fresh ready owner.

## Completed checks

- 28 unique focused native functions pass across the affected selections, including existing exact-folder layout, preview file guards, store lifecycle and owner tests.
- Empty and ready/expanded layouts render at 900, 1112 and 1292 points in light/dark appearance. Equal paired widths/heights, bounded content, no outer empty-page scroll, recheck geometry and restore width pass.
- Initial render tests found half-point width drift. Whole-point split/card sizing fixes the discrepancy without relaxing the equality assertion.
- A 2,000-row result realizes fewer than 30 cells, retains its table viewport on selection, and filters to the expected row.
- Held-check tests establish that Stop/replacement wait for an in-flight preview before catalog retirement and that cancellation wins over a late error.

## Packaged-helper and live checks

Prepared 0.8.143 /389 built and passed strict/deep ad hoc signature validation. The exact bundled helper passed the dedicated native integration: actual PNG discovery/Vision ranking, paired serialized preview loads, real mounted comparison, unchanged fixture bytes, and changed/unowned/retired preview rejection. No global scan or removal plan was created. With the later rank regression and this integration, 29 unique native functions passed.

A separate signed QA copy uses its own bundle identifier, disposable home and port. Live 389 verified native folder/reference selection, real comparison, pointer plus arrow-key row selection, 1.5× zoom, in-pane enlargement and button restoration, filtering/clear with previous selection restored, Exact copies round trip and retained visual results. A 604-image fixture showed real comparison progress; Stop returned to the previous three-result display with explicit stopped status. No files were selected for removal.

The first chooser attempt did not produce a visible panel after immediately issuing the Go To shortcut. The app remained in the normal AppKit event wait and exited normally. A fresh launch and sequential observation verified exact-folder cancellation and both visual pickers without a production workaround. The cause of the first observation is not established.

Live 389 caught two shortcomings: Escape did not restore the list when focus had returned to the window, and accessibility text interleaved paired captions. The follow-up adds the existing app pattern of a cancel-action shortcut only while enlarged and separate accessibility containers for each image's metadata. Three affected layout functions still pass. Prepared 0.8.144 /390 passed packaging/signatures and the exact-helper integration. Live 390 verified the native pickers again, completion of 604 images into 603 results, Escape restoration with the list and its selection, and separate Reference/Comparison metadata containers. Scrolling to the last row then exposed truncated ordinal labels: unconstrained native text-cell size exceeded both the old constrained intrinsic measurement and an initial 44-point trial. The new regression explicitly checks reuse through rank 20,000. Final 52-point sizing passes all four layout functions, including the native-cell-size reuse regression. Prepared 0.8.145 /391 passes strict/deep signature verification and the exact bundled-helper integration. Live 391 repeats the native picker → 604 images → 603 results flow, expansion/Escape, scrolling to the last row and selecting it. The final screenshot visibly shows 599–603 in full with the matching comparison image and separate metadata groups.

## Preservation and cleanup

All 575 pre-existing artifact hashes and 604 owned image hashes remain unchanged. Prepared 389–391 and the closed isolated QA copy are retained. After the owned app/helper exited and the QA port closed, identity/owner/no-open-file checks allowed removal of 1,820 completed Go-cache/render files using 170,283,008 allocated bytes. The single reusable Swift scratch remains for ongoing work. This is artifact allocation removed, not a claim about net APFS free-space growth.

## Limits

This does not close varied real-library ranking accuracy, PDF similarity, original-resolution inspection, real cloud-provider acceptance, whole-app memory/frame-time measurements or the separately recorded exact-mode first-paint defect. All seven parent workstreams remain open.

## Retained evidence

[Light component render](native-image-ui-light.png), [narrow dark component render](native-image-ui-narrow-dark.png), [real-helper mounted result](native-image-ui-real-helper.png), [structured checks and package identity](native-image-ui.json). Live observations above are separate from these mounted renders.
