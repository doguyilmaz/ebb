# Apps: result freshness and file explanations

This step develops the Apps review journey on `feat/native-redesign`. Final candidate **0.8.55 /301**, source `3e38ca8`, is prepared separately; the broader redesign and reference-coverage work remain active.

| Before | After | Why |
| --- | --- | --- |
| The detail header showed one reviewable total; kept or unknown data was easy to overlook | Separate app and data measurements, with unknown and partial totals distinct; the footer still totals the actual selection | Explain what occupies space without equating every measured byte with a removal choice |
| “Files checked” had no time, while the selected library cell could still announce “Not checked” | A result receipt timestamp and phase-specific library caption; expired and refreshing results remain explicit | Communicate the displayed result's age without inventing a scan completion timestamp |
| Discovery relation was discarded when making native file nodes | A native information action explains identifier/name/known-location/group association, retention reason, source and full location | Let people investigate a file without reading long paragraphs in every row |
| Native menus and checkbox actions retained old file-node objects across a new result | Actions require the current node instance; replaced evidence closes its popover | A stale selection or menu cannot act on retired ownership information |
| A live recheck returned an unhighlighted, scrolled file list to the top | Preserve the top visible file key and its reading offset through AppKit layout | Keep the same context even when new files are inserted above it |

The result timestamp is captured locally when a ready result is received. It is explicitly labeled **Result received**; it is not the engine job's creation time or a fabricated completion time. Expiry and revalidation still determine removal eligibility. A selected-app check and a disk-scan size inventory remain separate sources.

App/data metrics include kept locations when their sizes were measured. Unmeasured locations display an em dash; an incomplete aggregate with a useful positive lower bound is prefixed with ≥. A zero lower bound remains unknown rather than displaying “≥ 0 B.” Overflow cannot turn into a plausible size. During refresh or expiry, the footer shows the previous selection against the displayed inventory, explicitly marked as previous; the review button remains disabled until a ready context exists and review still intersects with that current context. Discovery explanations never add removal authority, and shared/uncertain/kept paths remain excluded.

The new row information surface is read-only. Refresh, replacement and teardown retire its content. Native disclosure, Space selection, Copy location and Show in Finder remain. Kept groups can still be expanded, and no result is truncated from the underlying inventory. The existing full-path and app identity surfaces remain available.

The stale-node issue is a UI ownership defect, not evidence that an unsafe removal succeeded: final review already intersects selected paths with the current inventory and uses the existing checked context. This change also rejects stale copy/reveal menu targets.

The full native suite at source `9bb36d0` passes **713 functions** (479 successful XCTest functions, two optional integration gates skipped, and 234 Swift Testing functions). New checks cover partial/unknown/zero/overflow measurement, result receipt semantics, protected discovery relations, retired row/menu actions and readable evidence popovers. Ready/expired/refreshing states preserve the native outline frame at 610/781-point detail widths and in the 1112-point workspace. Previous checks remain visible but disabled for non-ready states. The initial compile caught the existing formatter's main-actor requirement; the presentation summary now uses that actor. No failing test assertion was weakened.

Live inspection of the intermediate `0.8.54 /300` demonstrated the file explanations, retained shared-file state and new timestamp/caption. It also reproduced a scroll-to-top defect after Check again, despite passing earlier scroll tests. Source `3e38ca8` adds top-file/offset restoration through the existing native scroll layout mechanism. Its **34 focused tests pass**, including an unhighlighted viewport with a new file inserted above the reading position. The intermediate package is preserved, not presented as the final candidate.

The final isolated `0.8.55 /301` repeats the same live CUA sequence successfully: the scrollbar stays at **0.8947368421052632** before and after Check again, the same files remain in view, and the four selected paths/16 KB remain. The protected-file explanation opens correctly on the replacement result and Escape dismisses it. Only the private QA app was launched and quit. Candidate, QA and normal on-disk target pass strict/deep signatures; comparison candidates297–300 are unchanged. The normal target was not restarted, and its earlier process remains absent. Preview and the installed helper are still observed. The final [evidence record](native-app-review-clarity.json) includes package fingerprints and test scope.

The full suite generated 447 component captures, not 447 manually reviewed screens. Ready/minimum-width/dark/expired and evidence-panel images were visually inspected; four representative captures remain under `images/redesign308-*`. Completed, owned build/render artifacts totaling **1,095,999,488 allocated bytes** were removed after all jobs drained.

This work does not establish complete Pearcleaner/Mole parity, whole-app leak freedom or physical trackpad/FPS quality. No real user app was removed or reset, and no host Homebrew/maintenance operation ran.
