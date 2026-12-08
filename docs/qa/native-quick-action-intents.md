# Quick actions by intent

November 17, 2026. Source `93d2676`; prepared **0.8.136 /382**. Scoped keyboard/navigation acceptance passes; whole-popover placement remains open. All seven parent workstreams remain open.

## User-facing behavior

The previous panel presented nine large cards in three narrow columns. It now exposes three named purposes—Make room, Manage apps, Care for your Mac—and shows three full-width action rows for the selected purpose. A short group-specific sentence explains the choices. Each row has a consistent icon area, a readable one-line title, its existing explanation and a navigation indicator. Color links the selected purpose with its actions; hover and keyboard focus have visible states without moving geometry.

All nine existing tasks remain, assigned exactly once. Search and the four utility controls (Check for changes, Refresh results, Service, Help) remain available. Existing availability checks and destinations are unchanged. Switching purpose does not execute an operation. Task selection still waits for native popover dismissal, uses the originating window and cannot replay a retired dismissal callback. There is no category transition animation or panel resize.

## Automated and component evidence

**54 unique functions pass:** 38 XCTest and 16 Swift Testing functions under QuickAction, Palette and CommandConnection. This includes retained tasks, native disposal/lifetime, command search scopes, delayed response rejection, retired connections and exactly-once dismissal handoff. Six rendered states cover all three purposes in light/dark appearance. Each panel is 620×476 points, without a scroll view; all task titles and group/utility controls fit. OCR accepts straight/typographic apostrophe variants rather than treating Vision’s punctuation normalization as a missing title.

- [Make room, light](native-quick-actions-space-light.png)
- [Manage apps, dark](native-quick-actions-apps-dark.png)
- [Mac care, dark](native-quick-actions-care-dark.png)

These renders verify presentation bounds, not physical frame pacing. No new scan, removal authority or safety promise is introduced.

## Live acceptance

An isolated signed copy of the exact prepared package used an owned QuickDisk fixture and separate bundle identifier, home and port. With the window active, Tab/Space moved from Make room to Manage apps to Care for your Mac. The visible panel boundary and row positions stayed fixed. Choosing Fix previews and search closed the popover and opened Maintenance. Reopening retained the selected Care group. Search then opened the native search panel; typing `duplicates` and pressing Return opened Duplicates. Escape dismissed a reopened quick-actions panel without navigation. No scan, maintenance operation or removal ran; the final status remained Ready to scan. The QA app was closed and its absence confirmed.

Both baseline381 and candidate382 showed the popover extending beyond the parent-window capture. That capture does not distinguish actual screen placement from capture cropping; full placement remains a separate gate. CUA exposed the parent window but not the popover accessibility subtree; keyboard input verified its internal controls. A coordinate click on the initially inactive popup instead activated/dismissed it, so pointer acceptance is not claimed. The default Search keyboard focus ring is conspicuous and still needs design review. These observations do not establish physical frame pacing or complete the wider search redesign.

## Preservation and cleanup

Strict/deep signature verification passed for the prepared package. All **108 prior comparison apps /540 recorded hashes** and the owned fixture file remain unchanged. The prepared package and isolated QA copy are preserved. After terminal build/test sessions, process/open-file checks and exact directory identity verification, the task-owned build, Go cache and redundant render scratch were removed: **13,029 files /1,387,102,208 allocated bytes**. The six evidence renders remain in this repository. [Machine-readable record](native-quick-action-intents.json).
