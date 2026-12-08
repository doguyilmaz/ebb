# Saved-review popover ownership — 0.8.14 /260

Date: 2026-11-14. Same `feat/native-workspace` checkout, no worktrees. Scope: saved-review presentation, teardown, and read-request ownership. No cleanup feature or screen is removed. Engine approval and execution policy, Go source and web source are unchanged.

| Before | After | Why |
| --- | --- | --- |
| Clicking Reviews in another window toggled a shared visibility flag off. | Each click either closes its own list or requests the list in the clicked window. | A second window should open its list with the first click. |
| Any popover close callback cleared the global visibility flag and consumed the pending review. | Close callbacks act only for their own popover and presenting window. | A late close must not dismiss another window's list or take its chosen review. |
| The visibility flag remained true until close completion; a click during closing toggled it off again. | Close start records the hidden intent. An explicit reopen waits for native close completion, then presents again. | Keep rapid close/reopen input without trying to present the same popover mid-close. |
| Teardown removed the delegate but retained hosted content and the button's action selector. | Teardown disconnects the action, releases content, clears its own pending presentation and cancels its owned review read. | Avoid retaining an unused store or allowing a detached control to trigger an action. |
| Review reads checked connection identity on success but not cancellation/window ownership; list-read errors lacked a connection guard. | Results and failures are checked against the active connection and optional presenting window. | Old reads must not open a sheet or show an error in a different session/window. |

The existing native popover animation is retained. No guessed timeout, sleep or extra animation was added. Apple's `didCloseNotification` is documented as occurring after the popover finishes animating offscreen; the chosen review is opened from that completion. [Apple NSPopover documentation](https://developer.apple.com/documentation/appkit/nspopover).

## Controlled reproduction

The original coordinator was compiled with only an injectable NSPopover constructor, allowing tests to control native close-start and close-completion notifications. **All four baseline tests failed, with ten assertion failures.** The same four tests pass with the fix. They cover window transfer, a late close consuming another window's choice, reopening during close, and hosted-store release after dismantle.

The retention test drains an explicit autorelease pool in both baseline and fixed runs while retaining the coordinator. This distinguishes a persistent hosted reference from temporary AppKit autoreleases. It proves release for this component teardown case; it is not an application-wide zero-leak claim. The baseline was repeated after adding the autorelease pool, with the same four failures/ten assertions.

Additional tests cover removal of the owning and unrelated toolbar controls, detached actions, choosing a review only after close completion, cancelling a pending read when its owner closes, uncancelled late success/failure after window transfer, and an old connection's failure preserving the current connection's message. Opening a chosen review asserts that no approve/execute/discard request occurs. Held network responses are released during fixture teardown.

A further controlled regression held the automatic refresh after an open failure. Closing the returned list did not cancel that read until a later representable update. Its dedicated test failed before the change. The native close-completion handler now cancels this owned read directly when no chosen review remains. Request tests use plain constrained content to isolate the coordinator from the real popover content's automatic refresh task.

## Final verification

The final release Swift suite passed **199 XCTest cases + 12 Swift Testing functions**. The new coverage comprises seven coordinator tests and five request-ownership tests; the window-transfer read test separately exercises late success and failure. The existing test-only weak-variable warning in NativeTableInteractionTests remains unrelated to this change.

The exact final 0.8.14 /260 packaged helper passed native integration and engine handoff smoke flows. Those include saved reviews, approval refusal, Trash, partial receipts, duplicate validation, app-data-only removal and undo. Strict candidate and closed private QA-copy signature checks passed. Helper SHA-256: `ead90926e52864cdda9c6910a3ddc7ebb301b93076866ca46c36c538038a810c`. The original QA installer was hash-verified unchanged.

The [evidence record](native-review-popover-ownership.json) contains exact counts, binary hashes, logs and owned-build cleanup allocation. No broad Go/web suite was repeated because neither source changed. Comparison packages and user directories were preserved.

## Remaining live verification

Live macOS automation failed at inventory with `Sky Computer Use native pipe startup failed`; browser inventory also reported `The browser access host is unavailable`. These tests invoke AppKit coordinators with nonvisible windows and a controlled popover subclass. They do not drive the real application, measure animation smoothness, certify actual popover timing, or prove whole-app multiwindow sheet behavior.

When the native host is available, test Escape/outside-click close, clicking Reviews again during its fade, opening a saved review, rapidly choosing another window, closing its owner during a read, reconnecting, and normal application quit. Confirm that the sheet opens only after the popover has disappeared, that there is one intended presentation, that focus and list sizing remain usable, and that no cleanup runs before explicit review approval. The prior detail-sheet and scan GUI gates also remain pending.
