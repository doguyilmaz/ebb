# Native scroll and ownership lifecycle — 0.8.10 /256

Date: 2026-11-14. Same `feat/native-workspace` checkout. No worktrees, installed service changes or user-data removal.

## Reproduced defect and scope

A regression using the exact production native table factory scrolls a 200-row list, applies a short list and returns to the long list across explicit layout calls. Before the fix, the saved origin of 4141 points returns as 8282 points; both the visible origin and its stored value fail. The original hand-built fixture also reproduced the doubling. Sharing the production constructor removes ambiguity about scroll/table configuration.

The ordinary GUI round-trip in the old 0.8.9 /255 bundle **passed**: Folder 035 and scrollbar value 0.1864238709095826 remained unchanged. This is not presented as evidence that every ordinary navigation was broken. The zero-size initial attachment test also passed before the fix. The defect is a rapid data/layout ownership case, not a blanket diagnosis of the earlier sidebar report from another project.

| Before | After | Why |
| --- | --- | --- |
| Restore is applied while reload/layout can still move the document | The native scroll view applies the target after `super.layout()` | AppKit owns document sizing and clipping |
| A reload's temporary bounds can replace the saved location | Ignore intermediate callbacks while updating or restoration is pending | Keep the person's actual position |
| Consecutive updates can arrive before layout | Preserve the pending restoration target introduced by deferred restoration | The new lifecycle keeps one coherent destination |
| A shorter dataset needs a valid reachable origin | Let `NSClipView.constrainBoundsRect` clamp it | Respect native geometry without manual timing guesses |
| Tests construct a similar but separate table | The app and tests share the same native factory | The regression exercises the actual configuration |

No animation, timer, sleep or delayed retry was added. Table sorting, multi-selection, cleanup choices, row virtualization and the custom header remain. Regression cases cover return to a long list, zero-size first attachment, consecutive updates before layout and clamping when data shrinks without clearing selections.

## Resource ownership and live memory evidence

The native map deallocation probe creates each map mode with rendered layers, tracking, accessibility children, hover and callbacks retaining a store. After releasing the view inside its autorelease pool, both the view and callback owner are released for Rings, Blocks and Columns. The SDK declares the accessibility parent weak. This is a specific native ownership probe, not certification of all hosting windows or asynchronous tasks.

The ordinary release QA process was sampled at startup, after eleven Large files visits and after twelve map-mode changes plus five in-pane expand/restore pairs. Full input, RSS, physical footprint, process CPU time, diagnostic counts and hardware are in [the evidence record](native-scroll-lifecycle.json). The `leaks` runs used `--noContent`; no full memory graph or allocation stack logging was created.

The reports include XPC cycles and anonymous NSArray/NSAccessibilityCustomAction diagnostics. This pass does not source-attribute these blocks to an application-owned cycle, nor establish that all are harmless. UI automation reads accessibility information, the app warms framework caches and background polling continues. RSS/footprint growth is therefore not labelled a proven application leak. The full native memory requirement remains open for broader attribution and workload coverage.

## Native QA and follow-up coverage

The generated scroll fixture contains 200 directory rows with one small entry each and a two-row sibling. The native table materializes the visible rows during scrolling. No cleanup was executed during the navigation workload. The fixture and comparison packages are retained until final candidate QA completes; only the generated fixture is removed afterward.

This audit also recorded two native Browse coverage gaps in [the follow-up scope](../NATIVE-BROWSE-COVERAGE.md): the native list does not expose the existing small-file listing path, and double-click folder navigation currently adds row selections to cleanup. They are not silently removed from the broader product objective.

## Final candidate observations

The final 0.8.10 /256 GUI retained Folder 035 and scrollbar value 0.1864238709095826 through seven checks: three long/short folder round trips, leaving/reopening Browse, recreating List after Rings, and Dark/Light appearance transitions. Native rows and their scroll gutter remained readable in both appearances. The generated 202-row directory fixture was verified and removed; no cleanup action ran against user or fixture files during navigation. The original QA installer hash is unchanged.

A fresh candidate process repeated eleven Large files visits, twelve mode changes and five in-pane expand/restore pairs after removing that temporary fixture. The same home was used, but scan metadata differs; these observations are not a controlled performance A/B. Generic diagnostic classes remained un-attributed. The review popover passed two verified normal open/close pairs. A tight close/reopen attempt remained closed, so the intended ten-pair rapid workload was not counted as completed; the transition boundary is an explicit follow-up, not silently described as smooth or fixed.

All 169 XCTest cases and twelve Swift Testing functions passed (181 functions total; six parameterized argument cases across two functions). Final packaged native integration and handoff checks passed against the recorded helper. Strict candidate and QA-copy signature checks passed. Go/web production code did not change in this wave; their broad suites were not needlessly repeated. The QA app and owned helper quit normally, original appearance and Browse mode were restored, and owned SwiftPM intermediates were removed only after all build/smoke jobs and QA ended. Allocation is recorded in the JSON evidence. Existing Preview and legacy service processes remained running.

## Limits

No actual user document/application was removed. The installed legacy service and Preview stay unchanged. Native QA is a finite workload with accessibility automation, not a frame-rate benchmark or universal zero-leak claim. Broader native UX, functionality, memory attribution and distribution work remain active.
