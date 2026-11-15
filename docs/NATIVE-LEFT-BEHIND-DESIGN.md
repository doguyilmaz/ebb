# Native Left behind workspace — integrated owner and review

The complete product objective remains in NATIVE-CRAFT-PLAN and NATIVE-COVERAGE. The app-owned opt-in observer, visible Left behind workspace, quiet inline status, native selection list and data-only inspector are now implemented. Live window interaction and smoothness remain separate verification requirements. See [integrated workspace evidence](qa/native-left-behind-workspace.md).

The Swift typed client and inspector bridge were implemented in `dc4d78d` and `d54bca5`. Installed-app and observed-candidate requests are separate enum cases. Observed checks start with no removal selection, retain a user's edited choice only for the same session/candidate, and clear it for a new disappearance cycle. HTTP 410 for an already retired inspection counts as released. Explicit metadata request deadlines and a real Swift-client/helper smoke path are also implemented. Metadata baseline/refresh calls have a 150-second HTTP deadline around the helper’s two-minute read, while keepalive/dismiss/stop use 30 seconds; long cleanup defaults remain unchanged.

## UI decisions

| Before | After | Why |
| --- | --- | --- |
| Library and Updates have no place for scoped disappearance records | Add Left behind as an Apps workspace, with its own selection and search | Keep installed-app browsing and historical candidates understandable |
| History is available only through the private API | Explicit “Watch for leftover files” action, while ebb is open; stop/forget controls remain visible | Explain lifetime and consent without a tutorial or automatic cleanup |
| Reusing the installed-app inspector would suggest removing/resetting an app that is missing | Reuse its native file outline, with a dedicated historical-app header and data-only review footer | Preserve native rows and safe review without misleading actions |
| A scan panel appearing/disappearing would move the file area | Reserve one fixed inline checking/status row and stable header/footer heights | Avoid progress-driven layout shifts |
| Default installed-app selection would carry into a leftover review | Empty initial selection, explicit caches/data selections and normal approval | A historical match is not consent to remove files |
| Technical paths/reasons can dominate the screen | App name and short state lead; locations, checked time and kept reasons use details/popovers | Stay readable for ordinary users while retaining advanced information |
| A large all-purpose scroller would obscure rows | Reuse the native small overlay scroll view, anchored list updates and native file outline | Keep predictable trackpad, keyboard and scroll behavior |

Retain ebb's current system typography, tide/green accents, roomy body text and restrained separators. Do not adopt generic landing-page, chatbot, serif-font or decorative card recommendations from the skill search. Keep list navigation immediate. Any optional transition must aid state continuity, honor Reduce Motion and leave row geometry stable. The latest UI skill guidance is evidence to assess, not a reason to override the established product direction.

## Owner and concurrency decisions

The observation is owned by EbbStore, independent of the selected Apps page. Use Swift concurrency and the existing coalescing native `AppLibraryFreshnessState`/`AppLibraryChangeFeed`. Keep the explicit session/candidate handles in memory only. A ten-minute keepalive serves the helper's thirty-minute idle lease; it is not a polling or readiness workaround. Observe the helper's returned locations, report omitted/unsupported roots as requiring manual checks, and never turn an FSEvent into absence evidence.

A private job captures the exact client and request nonce before start. Cancel/stop sends DELETE using that captured owner, cancels reads/feed/heartbeat and drains prior work before a replacement starts. Late acknowledgements cannot publish. Already-gone owners count as released. A failed release blocks replacement against the same client until retry; another connection must never receive the old owner's requests. The long-lived task must capture the state weakly, so deallocation can cancel and eventually release the helper owner even if a start acknowledgement arrives late.

Serialize refresh, keepalive and dismissal publication per owner. Coalesce invalidations while a read is active; defer metadata work during foreground scans/cleanup/inspection, package/system/helper work, app picking and open cleanup review. Use a small MainActor readiness gate fed by published activity values, not dispatch delays. The real refresh closure also checks the current store state. Existing helper-status checkpoints may wake a deferred read for an external busy lease; do not add a retry timer. At most one metadata request is admitted by this native owner at a time.

Starting a native watch after the baseline must request an initial refresh to close the baseline/watch-registration gap. A failed watch can retain a live session for manual checks, with an explicit attention state, until the owner stops; keep cleanup authority tied to the helper's current candidate and fresh review. Stop/dismiss/return/configuration changes must also retire the displayed inspection. Reuse ordinary approval, Trash receipts and Undo; no missing bundle enters a plan.

Foreground absent-app inspection and cleanup preparation first close the readiness gate, then await any already admitted metadata read. Cancellation stops only that waiter. This uses the owned publication boundary and Combine's [asynchronous publisher sequence](https://developer.apple.com/documentation/combine/publisher/values-1dm9r), without a delay or retry workaround. Native watch input validation checks lexical path components; Foundation can normalize valid existing `/private/var` and `/private/tmp` aliases to different spellings. Actual roots still resolve on the native queue, while helper API identity retains its configured spelling.

Initial baseline admission now also queues through foreground work. The captured client/roots remain owned; each temporary busy nonce is retired before a new one is admitted from a newer activity/status checkpoint. One buffered sequence preserves an idle event that arrived during the held POST. Stop/replacement/deallocation end that waiter, and a failed release cannot become an automatic retry. The waiting/preparing/ready presentation and shared empty-state message reserve are covered in [startup verification](qa/native-app-watch-startup.md).

The shared app-library freshness source owns opening, refresh and native shutdown in one cancellable task. A replacement awaits the retired worker, including a late opener or refresh. Stop clears retired diagnostics and publishes off before awaiting shutdown; it has no post-await phase write. The next admission begins in a fixed-slot preparing state. The original failures and lifecycle/geometry checks are recorded in [freshness lifetime verification](qa/native-app-watch-lifetime.md).

## Required verification before packaging

Use gated fixture clients and streams to prove cancellation-before-ack, late responses, same-client replacement drain, release failures, heartbeat/read serialization, deferred invalidation wakeup, partial/failed reads, ignored roots, dismiss/forget, reconnect/shutdown and state deallocation. No sleeps to make ownership tests pass. Component tests must cover empty/starting/checking/ready/unavailable/error states, long names, both appearances, narrow/default widths, selection/scroll retention and a stationary file-outline frame. Check the actual native window and menu/keyboard/trackpad behavior once live automation is available; component renders do not prove GUI smoothness or FPS.
