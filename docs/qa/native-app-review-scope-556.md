# What stays during app removal

In **0.8.310 /556**, a live app review names the app and shows whether it stays installed or goes to Trash. The review labels a partial check and offers a count of the recorded locations outside the proposed actions. Open that count to read each full path and its reason. A kept item that is already in the plan remains visible in the action list.

[Data-only review](native-app-review-decision-556.png) · [Locations outside the review](native-app-review-outside-556.png)

| Before | After | Why |
| --- | --- | --- |
| The app inspection could show protected locations, while its final review displayed the chosen paths alone. | The review captures the app identity, completeness and excluded locations from the live inspection that prepared it. | The person making the decision can check the boundary in the same review. |
| The first implementation used the portion below the summary for the excluded paths. | The excluded locations use the full review frame. Returning restores keyboard focus to the original button. | Three complete paths and reasons fit in the one-item acceptance window without scrolling. |
| The one-item window left the relationship text against its lower divider. | The live app review reserves 24 more points for a one-item list. | The title, exact-location preview and relationship fit above the footer. |

## Scope and verification

- The helper excludes paths already in the review, and it compares physical paths conservatively when a proposed move would cover a parent or descendant. Each remaining row carries only the observed path and reason. The engine continues to take execution targets from the reviewed items, with the existing inspection proof checked before execution.
- The mounted native tests cover the installed, selected and blocked app cases with long multilingual names in light and dark appearances. An isolated AppKit fixture with the real review view verified the three outside paths, their reasons and the lack of confirmation controls in the active accessibility tree. Escape returned to the same window geometry and restored focus with a single visible outline. VoiceOver speech remains unmeasured.
- Signed 554 and 555 executable, helper and metadata fingerprints matched across the 556 build. Older plans continue to decode through the existing review presentation, with scope available on reviews made from live app inspections.
- The Swift suite completed 973 XCTest entries, including seven skips, and 305 Swift Testing cases with zero failures. TypeScript type checking and 91 web tests passed. `go vet ./...` and app, server and cleanup race suites passed.
- The signed 556 helper passed all 15 owned app inspection checks, including scope before and after reopening within the review lifetime, exact selection, shared-file retention, Trash and byte-for-byte Undo. The separate native absent-app smoke passed the historical selection, reinstall refusal and restoration checks.
- The full Go runs surfaced separate FSEvents delivery timeouts and a scan fixture teardown that found the watcher directory still in use. FSEvents passed in isolation and in the serial run. The teardown test passed 12 isolated repetitions. The full Go gate remains open while watcher ownership is investigated.
