# Native history comparison and restore ownership

## Compare scans from the same source

Build **0.8.223 /469** brings History into the shared Storage and Browse frame. The trend identifies the recorded path. The comparison shows the difference between the two saved scanned sizes beside its From and To pickers. Swap scans reverses the comparison. Individual folder changes remain in the native, searchable table.

| Before | After | Why |
| --- | --- | --- |
| Scan records were grouped by path | A recorded filesystem identity creates its own scan source | Two disks mounted at the same path can have different storage histories. |
| Growth was visible in the trend and individual folder rows | The selected pair has its own signed scanned-size difference | The total is derived from the two scan sizes. Folder rows can overlap. |
| Opening a row relied on a double-click, Enter or a context menu | Open in Browse is visible beside the list and is available when the current scan covers that source | The action opens the current folder. Copy location remains available for an older source. |

Records without a stored filesystem identity remain comparable within their path group. The helper uses the same source lookup for automatic comparisons and growth findings. An explicit pair sent by other API callers keeps its existing contract. The native app checks the source and scan IDs in the response before showing rows. A regression reproduced a false +3.1 GB growth finding from a different source at the same path. The corrected case still reports growth when the two identities match.

The minimum-width comparison uses the same mounted fixture and window dimensions. [Build 468 History](images/history468-light.png), [build 469 History](images/history469-light.png), [build 469 long paths in dark appearance](images/history469-long-dark.png).

Foreground acceptance used an isolated native debug bundle with the exact helper from prepared build 469. Two saves of the first APFS image showed one changed folder and an 18,874,368-byte increase. Swap scans reversed the sign. Selecting the folder and pressing Open in Browse showed its exact path under `/private/tmp`. The live test caught Foundation shortening that path to `/tmp` during validation. The final check compares the recorded path components and rejects traversal segments.

A second APFS image then replaced the first at the same mount path. The helper returned no implicit comparison across the two identities. History retained the first image's comparison, identified the current scan as another source and disabled Open in Browse. Both sources were visible in the picker. Selecting the second showed its single saved scan. The final package's helper and aligned source picker passed the archived-source replay. All three fixture files retained their SHA-256 hashes. Both test images were detached afterward.

The full Swift run passed 860 XCTest and 269 Swift Testing functions, with seven optional XCTest skips. After the final picker alignment, 26 minimum-size layout states passed in light and dark. At 1112 × 704 points the matched loading, comparison, failure and filter states retained a 222-point list viewport. The list regression mounts 10,000 changes and checks native cell reuse and scroll position. Go tests passed in 30 packages, including race runs for app, detect, history and server. The final packaged helper passed the bound-scan smoke check.

Both prepared apps passed strict signature checks. Build 468 retained its executable, helper and metadata fingerprints. The checkpoint's test bundle, disk images, build scratch and logs were removed after the checks. The four scratch directories contained 1.93 GB of allocated blocks. Whole-app frame timing remains open.

## Earlier history comparison

Implemented in the existing `feat/native-workspace` checkout on 2026-11-14. This is a focused native History redesign and asynchronous restore/comparison ownership pass within the continuing product audit. It does not complete the broader Removed files receipt redesign or reference-feature inventory.

## Final experience

History keeps a saved-scan trend above a fixed comparison workspace. The full root path remains available in the folder picker, including roots with identical leaf names. From/To pickers retain reverse comparisons rather than imposing chronological labels. Rings/disk maps are separate; the existing history trend and in-pane expansion remain intact.

The comparison uses custom AppKit table cells with a readable folder name/location, From size, To size and signed change. Orange/teal text and a small relative change bar distinguish growth and shrinkage. The colors are the same existing ebb values, now also available to native cells. Names and locations truncate inside their column rather than expanding the document. The native header aligns with value columns, and the footer remains fixed.

All nonzero, non-root folder changes **returned by the engine** remain available; the full page no longer stops at 40. Name/path search and All changes/Grew/Shrank filter that complete response locally without another network request. The engine still returns explanatory folder changes at its 10,000,000-byte default threshold; this is not an inventory of every changed file. Parent and child changes can overlap, so row deltas are not summed into a misleading disk total. The Storage overview retains its existing 40-row preview and now discloses that limit; the existing History link leads to the complete page.

The native table owns scrolling and virtualization. Metadata refresh for the same comparison/filter context preserves highlight and scroll position. Page state retains the last comparison context’s scroll offset across view recreation; a new comparison/filter starts at the top. Return/double-click and the context menu open the recorded path in the **current** scan. Copy location retains the exact path. Saved scans may describe a folder that the current scan no longer contains; this pass preserves existing navigation semantics and does not invent historical file access or automatic restore from a scan snapshot.

Loading, failure, empty response, no matches and disconnected states share the same table frame. Loading/error/absent-data states disable table actions. Retry restarts the comparison; disconnected state offers reconnect. Those states do not insert a separate progress card that pushes the list down. The chart can still expand inside the app pane. Visual review found that a single scan lacked a visible date and its expanded view kept an empty From picker. The final view shows the scan date and replaces comparison pickers with a date when there is only one scan. Native table selection gives keyboard feedback without a large rectangular focus ring.

## Asynchronous ownership

A comparison input identity includes the client object, root, From/To scan IDs, results revision and retry attempt. Changing only the client therefore restarts a mounted comparison even when scan IDs stay the same. Each load also owns a generation: a late uncancelled success/failure cannot replace a newer result, clear its loading state or set its error. Clearing the page invalidates pending work. Cancelling the current load releases its loading state without publishing a result/error. Root reconciliation and same-root selection rules remain in place.

Table/menu actions carry their dataset generation and recorded path. Changing data or context, disabling/re-enabling, and dismantling retire those commands. Current actions are resolved against current rows; a retained old menu cannot open/copy a replacement comparison. Teardown disconnects native delegates, data source, target/actions, scroll/keyboard/menu callbacks and retained rows. Scoped callback-owner checks cover this lifecycle, not a universal leak-free claim.

Restore requests capture their client and check it and cancellation before invalidating current results, refreshing, or writing an error. An older response cannot affect a new connection. A request identity also owns the busy message so an old restore cannot clear a newer restore’s busy state. A same-client success still performs the existing refresh, and the engine’s identity/no-overwrite checks remain unchanged. These UI guards do not roll back an operation already accepted by the old engine.

## Evidence

[Machine-readable record](native-history-workspace.json) contains final test counts, package hashes, scale/layout measurements and cleanup.

Five baseline functions failed with **eight assertions**. To expose the same logic to tests, the original comparison body and original 40-row predicate were moved into focused helpers without changing their behavior. Two assertions showed that 120 changes became 40 ending at Folder-39; one showed an old comparison replacing the new result; two showed an old failure clearing new loading/setting its error; two showed old restore success invalidating/reading the new client; one showed old restore failure replacing its message. The corrected implementations pass those tests.

All **208 XCTest + 94 Swift Testing functions** pass, including 17 new History/restore functions. Additional controls cover same-client restore refresh, cancellation, two overlapping restore request lifetimes, clearing/cancelling comparison requests, root/zero exclusion, complete-response search/direction filters, retired native menus/actions, current Return/open/copy callbacks and teardown. A mounted nonvisible HistoryView test changes only its client while a comparison is held and observes the new client request/result; it does not merely compare synthetic key values. URLProtocol and gated read fixtures use dummy inputs; no real restore is performed by those UI-state tests.

The 10,000-change native fixture creates **6 name cells** and retains y=5,000 plus its highlighted path during a metadata refresh. This proves the named virtualization/position invariant, not FPS or a whole-app speedup. Twenty-six nonvisible component renders cover thirteen states in light/dark at the declared 1112×704 workspace minimum: normal, loading, error, empty, no matches, grew, shrank, long mixed-script name, one scan, no history, disconnected, expanded chart and expanded single scan. The list viewport remains **253 points** high across populated/loading/failure/filter/disconnected states. Fixtures retain 120 complete rows or 60 direction matches; their displayed viewport is intentionally virtual. Retained examples: [normal](native-history-normal-light.png), [loading](native-history-loading-dark.png), [error](native-history-error-light.png), [long name](native-history-long-dark.png), [disconnected](native-history-disconnected-dark.png), [single scan](native-history-single-light.png), [single expanded](native-history-expanded-single-dark.png) and [expanded comparison](native-history-expanded-dark.png). The earlier [single-scan render](native-history-before-single-light.png) records the missing visible date before the final visual correction.

| Before | After | Why |
| --- | --- | --- |
| Full comparison silently stops at 40 paths | Native virtual table retains all returned nonzero/non-root changes | Keep later changes accessible without a long document |
| A single scan has no visible date and expansion keeps an empty comparison picker | Visible scan date and a single-scan expanded heading | Explain which scan is shown without a nonfunctional control |
| Progress/error paragraphs move the change list | Fixed table area, overlay state and fixed footer | Keep reading and control positions stable |
| Names/full paths and change bars share a compact repeated row | Native name/location, size columns and signed change cell | Improve readability and comparison scanning |
| No local change search or direction view | Search and All/Grew/Shrank over the complete response | Reach a particular folder without losing details |
| Comparison task identity includes only From/To IDs | Client/root/revision/retry identity plus load generation | Reject obsolete results and restart on reconnection |
| A cancelled current comparison can leave loading true | Current generation owns cleanup even on cancellation | End the loading state without showing a cancelled error |
| A retained menu keeps a path after its table context changes | Generation-validated actions and explicit teardown | Keep native commands tied to the displayed dataset |
| Old restore responses invalidate/refresh or overwrite a new connection | Captured-client/cancellation checks and busy ownership | Preserve current UI state while retaining successful restore behavior |

## Limits and next work

Computer use again returned **“Sky Computer Use native pipe startup failed”** and **“The browser access host is unavailable”**. No external UI was driven with shell events or AppleScript. Pointer hit-testing on the live chart, real menus and focus traversal, trackpad inertia, native motion and actual screen-reader traversal remain pending. Static/native-component evidence does not close those gaps.

This pass does not redesign the Removed files receipt document, add operation-log pagination, alter the engine’s restore/file identity behavior, or claim full receipt failure-mode coverage. In particular, the source path where a restore has moved a file but receipt append or scan refresh fails still needs outcome-level validation and handling; it is not represented here as a reproduced security vulnerability. These remain in the wider audit.

Validation recovery: the first implementation compile needed an explicit Foundation import for UUID/CGFloat. The positive restore control initially selected the legacy review API while its fixture only modeled the modern review endpoint; its fixture now declares the modern capability and exercises the successful refresh. Existing source guards also retained the overview’s separate HistoryChanges preview rather than accidentally deleting that caller. These intermediate failures are separate from the five product-baseline functions above.

No backend endpoint, filesystem mutation, elevation or third-party code/assets are introduced by this pass. The exact final 0.8.20 / 266 helper passed native integration and handoff checks in disposable homes. The candidate and closed private QA copy pass strict signatures; the preserved installer hash remains unchanged. The QA app was not launched; the installed daemon, comparison apps and preserved QA fixture remain separate.

After all owned jobs and executable processes were terminal, `macos/.build` (**477.8 MiB allocated**) and all three completed render directories were removed. Nine small review images and the text evidence logs remain. Comparison apps, the installed daemon and the preserved private QA fixture were kept.
