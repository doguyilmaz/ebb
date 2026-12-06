# Native app library — 0.8.19 / 265

Implemented in the existing `feat/native-workspace` checkout on 2026-11-14. This pass addresses native app-list interaction, retained removal choices, scrolling and icon ownership. The broader native design, functionality and reference audit remains open.

## Interaction and presentation

Searching temporarily displays matching applications without overwriting the user’s chosen app. Clearing the query restores that choice; explicitly choosing a result makes it the new choice. The first available app is selected when the page/inventory first appears without an existing choice. No-result searches preserve the underlying choice while showing the existing empty-result state. Choose app, drop, Finder handoff, export, sorting, exact related-file selection, reset and removal review remain available.

A user’s edited removal selection is retained **in memory per application** while browsing/searching. Returning to an app no longer reselects files that were deliberately kept. Reconstructed selections intersect the current inventory’s removable paths: missing, shared, Apple/protected bundle locations stay excluded, and newly discovered paths are not added to a remembered selection. An explicitly empty choice remains empty. Removing an app from the current inventory drops its saved choice; late callbacks cannot recreate that retired entry. Nothing is persisted as permission to delete, and the existing planner, explicit review and execution-time safeguards still apply.

The native app list now uses AppKit text/image cells, preserving ebb’s typography and custom row selection. Each row shows a readable name, combined size, containing-folder name and a native running indicator. The complete path remains in help and the combined accessibility label, which also describes running and Apple status. Folder names help distinguish common Applications/Downloads copies; matching folder names can still require the full-path help/detail. The change does not infer a unique identity from a display name.

The table keeps native scrolling and keyboard selection. Running-app notifications refresh only existing visible cells instead of reloading all rows and scrolling back to an offscreen selection. Same-order metadata refresh restores the old scroll origin after native document layout. A new explicit selection or changed order still brings the selected path into view. The app list is disabled during inventory loading; disabled/detached selection callbacks cannot change app choice. The custom row selection retains keyboard feedback without the table’s large focus-ring rectangle.

## Icon and lifetime ownership

A small native icon view is shared by the app list and app detail wrapper. Changing its represented path clears the old image synchronously and shows the new app’s initial until its icon is ready. Reads use the existing actor-backed thumbnail/cache loader and pass immutable image Data across the actor boundary. NSImage/view mutation stays on the UI actor. Cancellation, request identity and detached-state checks reject a late image for an older app. The view task captures the view weakly across the read, so an uncooperative reader cannot retain a closed view. Dismantle cancels the task and clears image/path state.

App-list teardown disconnects data source/delegate and the binding, cancels icons in tracked cells, clears data and refuses later updates. Scoped retained-view and weak-reference tests cover these owners. They do not establish a universally leak-free application.

## Evidence

[Machine-readable record](native-app-library.json) records final test totals, component geometry, scale observations, exact package hashes and cleanup.

Four regression tests failed with **eight assertions** against the committed baseline. A status refresh pulled a manually scrolled list from y=5,000 back to y=46,210 at its selected app. Search overwrote the prior selected path (two assertions). Returning to another app reselected a cache path that the user had kept. Default representable dismantle retained the binding owner, delegate, data source and one data row (four assertions). The same tests pass after the corrections.

All **208 XCTest + 77 Swift Testing functions** pass, including 15 new functions in this pass. The additional checks cover explicit search-result choice, empty search results, empty remembered removal selections, changed authorization/shared/new targets, retired inventory choices, disabled callbacks, same-order metadata refresh, and 10,000-row native virtualization. The 10,000-app fixture mounts **7 cell views** and performs **200 running-status updates with zero full reloads**, preserving the scroll origin. Cells contain no SwiftUI hosting view. The JSON records the local load/update timing; it is a component observation rather than a before/after speedup measurement. Gated icon reads cover immediate old-image clearing, a late read after a newer icon, teardown, and releasing the view while a reader ignores cancellation. No sleeps are used to establish those request orderings; tests await their owned task/continuation handles.

Eighteen nonvisible component renders cover normal, matching search, no matches, long mixed-script names, duplicate names in different folders, running, kept-file selection, loading and empty inventory, in light/dark at the declared 1112×704 workspace minimum. The list preserves a 330×521 visible area in populated/search/loading cases. Existing app-detail minimum-width, long-name, legacy-connection and protected/running action checks remain part of final validation. These are component renders, not live app screenshots. Retained examples: [normal](native-app-library-normal-light.png), [two copies](native-app-library-copies-dark.png), [running](native-app-library-running-dark.png), [kept data](native-app-library-kept-dark.png), [long name](native-app-library-long-dark.png) and [no matches](native-app-library-no-matches-light.png).

| Before | After | Why |
| --- | --- | --- |
| Running notifications reload the full list and can jump to an offscreen selected row | Update running indicators in existing visible cells | Keep the user’s current reading/scroll position |
| Search writes its first result into the underlying selected path | Temporary matching fallback plus explicit selection intent | Clearing a search returns to the app the user chose |
| Reopening an app resets every removable file to selected | In-memory per-app edited choices, intersected with current safe inventory | Respect files the user already chose to keep |
| Every row hosts an entire SwiftUI row | Native AppKit labels, icon and running indicator | Keep native cell ownership and bounded view creation |
| Identical app names show only total size | Name, size and containing folder; full path in help/AX | Clarify common duplicate copies without shrinking text |
| Reused icon state can retain a previous image until its new task finishes | Clear on path change and guard late image completion | Keep each icon tied to its represented app |
| Default list dismantle leaves callbacks/data attached | Explicit binding, delegate, data, cell and icon cleanup | Give the native list an end of ownership |

## Verification limits

Computer use returned **“Sky Computer Use native pipe startup failed”** and **“The browser access host is unavailable”**. No external UI was driven through shell events or AppleScript. Live keyboard focus/traversal, real pointer menus, trackpad inertia, actual app icons across installed apps and perceived motion still need live validation. Synthetic scale/cell counts do not prove FPS or a whole-app speedup.

The first two new icon image-identity tests exposed an invalid color-space setup in the tiny test bitmap fixture. The fixture was replaced with explicit RGBA/CGImage data before final verification; that failed fixture is not counted as a product baseline defect. The cancellation/ownership checks and their task ordering were retained.

This is a native-only pass. No engine endpoint, app-discovery rule, shell operation, deletion authorization or third-party source/assets are introduced. The exact 0.8.19 / 265 packaged helper passed native integration and handoff checks in disposable homes. Both the candidate and closed private QA copy passed strict signatures, and the preserved installer hash is unchanged. The QA app was not launched; the installed daemon, comparison apps and preserved QA fixture remain separate.

All owned build/test/package/smoke jobs and candidate/QA executable processes were confirmed terminal before cleanup. The `macos/.build` tree (**470.5 MiB allocated**) and both completed render directories were removed after retaining six review images. Small text logs remain. Comparison apps, the installed daemon and preserved private QA fixture remain intact.
