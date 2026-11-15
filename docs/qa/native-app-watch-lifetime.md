# Native app-watch lifetime and retired diagnostics

A gated reproduction on the previous implementation established three defects before changing the source: stopping retained the old omitted paths and issues; a replacement that failed to open displayed those old diagnostics; and a late stop completion turned a new watching source off. The original three cases produced five assertion failures. These findings concern app-library/left-behind observation, not disk-scan speed or the earlier unexplained execution refusal.

| Before | After | Why |
| --- | --- | --- |
| Stop retains warnings about the retired scope | Stop clears those diagnostics immediately and drains its owned worker | “Stop & forget” must not leave an orange automatic-check warning |
| A failed replacement reuses the previous scope’s paths/issues | Each admission starts with its own empty diagnostics | Explain the current failure without blaming unrelated locations |
| An old stop sets the phase after awaiting native shutdown | Stop publishes off before waiting and never publishes after the wait | A late completion cannot turn the replacement off |
| An opening or refreshing predecessor can outlive explicit stop without an owned join | One owned task covers opening, refresh and native shutdown; replacement awaits its predecessor | Keep native sources and in-flight callbacks serialized |
| Preparation has no explicit state | Short preparing copy and the existing fixed 18-point native progress slot | Show ongoing work without adding a panel or moving the list |

The source uses the existing main-actor model, one task per admitted observation, a newest-one invalidation/readiness buffer and an owner identity. Cancellation propagates to that task. A native source returned late is stopped before another source can open. A cancelled refresh that returns late cannot publish its old warning. No retry timer, delay, blocking queue hop or file operation was added. Catalogue contents, list identity and manual refresh remain separate from watch diagnostics.

Additional gated cases cover an opener that ignores cancellation until released, a held refresh, cancellation of the caller, and the actual RemovedAppsState stop/forget presentation. Event order proves old cancellation/shutdown completes before the new source opens. Existing 10,000-invalidation coalescing, readiness, partial-result and state-deallocation checks remain in the native suite. This verifies the exercised lifetimes, not a universal absence of memory leaks.

Component verification includes off/preparing/watching/refreshing/partial/failed, both appearances and 900/1112-point library panes. The native list remains 330 points wide and its frame is identical across phases; the 430 ×420-point status popover and its small overlay scroller remain stationary. Long Unicode names/paths and a shortened oversized error are retained in the fixtures. These are offscreen AppKit/SwiftUI component checks, not evidence of live focus, scrolling, animation frame delivery or full-window UX.

## Final verification

Sources `c94b500`, branch `feat/native-workspace`. Prepared **0.8.45 /291** contains the change. The ordinary complete native run passed **424 XCTest +230 Swift Testing =654 tests**; the real-helper scenario was the one gated-out case. It passed separately against both the previous helper and the exact new package helper, including foreground handoff, native FSEvents, fresh empty selection, explicit approval, data-only Trash/Undo and stop. The helper fixture created no global scan and launched/registered no app. No Go, web or API/wire source changed; prior Go/vet/race/web checks were not repeated for this Swift-only change.

The focused lifetime/layout/RemovedAppsState run passed 24 cases. Component checks produced 36 captures: twelve popovers and twenty-four library panes. Reviewed retained images: [preparing library at 900 points](images/native-app-library-preparing-900-light.png), [preparing status in dark appearance](images/native-app-library-preparing-status-dark.png), [stopped status in light appearance](images/native-app-library-stopped-status-light.png). The images are unchanged native bitmaps.

The isolated QA copy was updated while closed, preserving its private identity/environment and fixture installer. A live-window attempt on the new candidate again returned “Sky Computer Use native pipe startup failed”. QA remained closed; no shell UI fallback was used. Do not repeat this unchanged pipe failure on every small build. Actual focus, keyboard/trackpad behavior and frame delivery remain unverified until live access works.

After every owned build/test/helper job exited, **1,015,787,520 allocated artifact bytes (about 0.95 GiB)** were removed from this pass’s identity-checked build and render roots. This sums artifact `st_blocks`; APFS physical free-space recovery may differ. The final app, the previous comparison packages and three reviewed PNGs remain. Six bundle signatures, the current/normal fingerprints, closed QA, fixture installer bytes and the original normal/Preview/installed-service process identities were verified again after cleanup. Unrelated `.agents` and `semantic-review` files were preserved.

[Exact regression, source, package, image and cleanup evidence](native-app-watch-lifetime.json). The earlier unexplained 0.8.41 execution refusal remains open. The library page’s render-driven `Just(canRefreshQuietly)` signal is a source observation to reproduce before classifying any retry defect; it is not a confirmed finding in this pass. Broader UI polish, reference feature coverage, live interaction, distribution and performance review remain active.

Follow-up: the [mounted Apps-view readiness audit](native-app-library-readiness.md) exercised the actual foreground/idle sequence and slow native shutdown across page changes. It did not reproduce a retry loop in that sequence; the publisher remains unchanged. This supersedes the source-only observation above without claiming universal retry coverage.
