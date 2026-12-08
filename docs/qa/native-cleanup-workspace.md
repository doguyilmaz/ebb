# Native cleanup workspace — 0.8.17 / 263

Implemented and reviewed in the existing `feat/native-workspace` checkout on 2026-11-14. This addresses the reported cleanup presentation, long details, interaction and native-performance concerns. It does not claim completion of the larger design/feature audit.

## Final flow

The cleanup page keeps a native category/item outline on the left and an independent inspector on the right. Selecting a row inspects it; the checkbox or Space adds/removes it from the review selection. Category checks preserve partial selection and exclude ignored/manual items. Collapsing an inspected child moves inspection to its category. Filters retain checked items outside the current view and explicitly disclose that count. The total at the top describes **shown items**, using the same category/search/safety filter as the list.

The inspector keeps its heading, Overview/Locations control and action footer fixed. A long title may occupy two readable lines. Overview distinguishes why an item exists, the removal impact, action/tool details, shared-copy information and optional evidence/context. All evidence and notes remain accessible, rather than only six evidence entries. Ask is retained behind a contextual disclosure. User notes open in a compact native popover. Ignore/stop-ignoring remains available when connected; manual and ignored items show their state instead of an empty removal action.

**Locations** retains every target recorded in the finding. It supports name/path search, size/name order, a native virtual table, full-path copy and Finder reveal. A parent/leaf title distinguishes repeated filenames; the full path remains available below, in help and through Copy location. No filesystem reads are needed to draw those rows. Folder/file detail disclosures reuse the complete location browser instead of silently displaying only the first 50 targets.

The per-item review button includes only that item; a category review explicitly includes all eligible items in that category. Existing multi-item review remains in the workspace status bar. Neither flow executes cleanup without the existing review/confirmation path. The request uses the existing **`ui`** source, so reopened app reviews remain executable and compatible with the existing API. The source label selects presentation, not authorization; the engine still enforces approval and execution-time checks.

## Native ownership and performance

AppKit owns outline/table virtualization and scrolling; custom cells retain the ebb typography, palette and selection treatment. Row metadata refresh restores the same highlight and scroll origin after layout. Detail expansion no longer inserts paragraphs or file lists into the main document. Headings, status rows and footers keep their geometry across loading, missing, ignored, busy and failed states.

Location ordering/filtering runs on a Swift actor. It caches index arrays for the current dataset’s name and size order, checks cancellation between batches and returns immutable rows. SwiftUI body evaluation and checkbox updates do not sort the location list. A Foundation probe with 10,000 deterministically permuted paths measured about **84.5 ms** for natural-name sorting and **14.3 ms** for one search on this host; that cost motivated moving preparation off the UI actor. This probe is not a whole-app benchmark or a measured app speedup.

A structured view task owns preparation. A request identity and cancellation reject late results, including an older uncancelled request. The UI distinguishes preparation from an actual empty result; retained rows cannot reveal a replacement row while preparation is pending. Finder callbacks carry path identity rather than a mutable row index. Teardown disconnects controls, delegates, data sources, bindings and callbacks, then releases retained data. Scoped weak-reference tests verify the named owners after their work settles; they are not a universal leak-free guarantee.

Ignore requests capture their client. If the app connects to another client before a response completes, the old completion cannot remove current selections, invalidate/reload the new page or overwrite its current error. Cancellation also prevents those UI writes. This does not roll back a request already accepted by the old service.

## Evidence

[Machine-readable record](native-cleanup-workspace.json) records the final test totals, package hashes, state geometry, scale measurements, integration and cleanup outcomes.

Two personal-data baseline assertions failed: the old picker total included 210 fixture bytes while the list showed 140, omitting the legacy `userdata` label. The shared predicate now includes current/legacy personal labels and managed-system guidance consistently. Category and search also apply to the displayed total.

Two annotation baseline tests failed with **five assertions** against the original committed implementation: an old success cleared the new connection’s selection, invalidated/reloaded its page and reported success; an old failure overwrote its error. The same controlled transport tests pass with client/cancellation guards. A same-client success remains covered and preserves unrelated eligible selection.

All **208 XCTest + 46 Swift Testing functions** passed. The native outline scale fixture contains 10,000 cleanup items. It retains all rows while mounting only a small visible cell set; exact counts/timing are in the JSON. Separate 6,000-target tests retain the last location and preserve highlight/scroll across metadata refresh. These prove bounded view creation and the specified ownership/position invariants, not actual trackpad inertia or a frame-rate target.

Thirty nonvisible component renders cover eleven complete-page states in light/dark at the declared 1112×704 workspace minimum, plus loading, failure-with-retained-data, no-match and empty-location panels in both appearances. Native geometry checks retain at least 400 points for the category list and 200 points for the populated location list. The complete-page checks measured **462 points** for the category list and **238 points** for the populated location list. The isolated 690×360 location panel preserved **261 points** across all four states, with retained rows disabled during preparation/failure. These are component renders, not live app screenshots. Retained examples: [normal](native-cleanup-normal-light.png), [category](native-cleanup-expanded-dark.png), [long title](native-cleanup-long-dark.png), [locations](native-cleanup-locations-light.png), [hidden selection](native-cleanup-selected-dark.png), [personal data](native-cleanup-personal-light.png), and [failed preparation](native-cleanup-locations-failed-dark.png). The original [expanded list](native-cleanup-before-expanded-dark.png) and [mismatched personal filter](native-cleanup-before-personal-light.png) remain for comparison.

| Before | After | Why |
| --- | --- | --- |
| Expanding a cleanup item inserts its description and up to 50 paths into the main category document | Fixed native outline plus separate Overview/Locations inspector | Other categories and checked items stay reachable while reading details |
| Nested rounded category containers surround long inline content | Flat custom AppKit rows and one calm inspector surface | Clarify hierarchy without repeated card backgrounds |
| Personal-data total and visible rows use different safety predicates | One predicate and a total computed from the shown items | Counts describe what is actually on screen |
| Targets after 50 and evidence after six are silently omitted | All recorded targets and evidence remain accessible with virtualization/disclosure | Preserve functionality without flooding the default view |
| The first full-location draft sorted as part of view evaluation | Cancellable actor preparation with cached index orders | Avoid repeated natural-language sorting on the UI actor |
| Repeated filenames dominate target rows | Parent/leaf titles plus full recorded paths | Distinguish locations without shrinking the text |
| The first native-table draft used row numbers for Finder callbacks | Finder action is tied to the original path and validated against current rows | Reveal the intended location, then refuse retired or detached actions |
| An old ignore response can mutate a new connection | Client/cancellation guards | Preserve the current page, selection and error ownership |

## Validation limits

The computer-use inventory again returned **“Sky Computer Use native pipe startup failed”** and **“The browser access host is unavailable”**. Live input, focus rings, real menu/popover operation, trackpad scrolling and motion timing remain pending. No native UI automation was substituted through shell events or AppleScript. Nonvisible AppKit component tests, native source checks and transport fixtures do not close those live-interaction gaps.

The packaged helper is exercised only against a fresh disposable Demo home. Prepare/discard a single finding review preserves its recorded targets; the existing integration still covers scan, plans, approval, Trash/undo, app reset, duplicates, saved reviews and partial receipts. Installed/Preview apps and the preserved private QA fixture remain separate. No real cleanup is used for design QA. Final strict signatures and closed QA-copy checks are recorded in JSON.

Go/web sources do not change in this pass. No new backend endpoint, shell execution, elevation or third-party source/assets are introduced. This is a focused correctness/UX review, not a new complete security audit, reference parity, whole-app leak proof or App Store readiness assessment.

After every owned build/test/smoke job finished, the `macos/.build` tree (**463.8 MiB allocated**) and this pass’s superseded temporary renders/baseline backup were removed. Comparison apps, the installed daemon and the private QA fixture were preserved.
