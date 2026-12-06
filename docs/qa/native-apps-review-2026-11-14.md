# Apps / menu bar change review

Target: uncommitted native changes after `bda8821`, on `feat/native-workspace`. Reviewed the changed call paths, new AppKit data sources, selection inventory, menu lifecycle and surrounding planner/engine ownership code. The `review-agent` skill was applied as a read-only review phase by the implementing agent; this is not an independent review.

## Finding

**[P2] Reset cleanup filters from the menu bar entry — `macos/Sources/EbbDesktop/EbbMenuBarController.swift`**

The new “Review cleanup” menu action originally only selected the Findings page. After using the developer/leftover quick action or a search, it reopened that restricted result instead of the general cleanup review. The toolbar's matching action already called `showCleanup()`. The menu action now uses the same method, clearing category/search/safety/ignored filters while preserving the user's file selection. `QuickActionTests` covers that state transition.

No further qualifying correctness findings were identified in this review pass. New native table sorting/selection and full 2,000-file outline retention are covered by focused tests. App-data selection excludes the application bundle; shared data and authorization-requiring bundles remain ineligible. The source planner independently restricts submitted app paths to that application's known related items.

## Gaps and residual checks

- Final active-window light/dark UI inspection is required after packaging; unit tests do not establish visual quality.
- Native status menu enablement and weak ownership have focused checks; automated menu bar interaction is limited by the available native UI surface.
- Memory measurement and actual fixture Trash/undo are separate verification steps. No zero-leak or complete-security claim is made.
- Review scope is this change. Existing engine lifecycle/security concerns belong to the broader source audit, rather than being labelled as regressions in this patch.
