# App-library view readiness audit

The previous lifetime pass left `Just(canRefreshQuietly)` as an unverified source observation: a fresh one-shot publisher is constructed when the Apps view evaluates. A synthetic refresh that always returns deferred would not establish an actual product defect. This audit instead mounts the real InstalledAppsView, its real freshness state and EbbStore refresh guard, using an owned URLSession protocol fixture. It does not change the application implementation.

| Before | After | Why |
| --- | --- | --- |
| Render-driven readiness is only a source suspicion | A mounted Apps view exercises a held real catalogue request and foreground handoff | Require behavior evidence before proposing a fix |
| Existing tests cover the refresh guard and coalescer separately | A regression joins view subscription, native change feed, request admission and publication | Catch a wiring error those separate tests would miss |
| The product coverage checkpoint names an older package | The checkpoint points to Prepared 0.8.45 /291 and its exact watch records | Keep the reviewable app and verification record aligned |

The view starts its actual page-owned observation task in an offscreen NSHostingView/NSWindow. An injected native change stream starts a catalogue request; a response gate holds it. A foreground action begins before that response is released. The real store guard defers publication, retaining the previous catalogue-read identity. Forty unrelated published updates, each followed by a requested native layout pass, must not admit another read while busy. Clearing the foreground owner resumes the retained event exactly once. Another forty such updates while idle must not create a read, and a new native event must still update the catalogue.

The checked HTTP write sequence is exactly one completed-but-deferred request, one idle resume and one new-event request. Each no-extra-read observation uses an inverted expectation over 150 milliseconds; it is a bounded regression, not a claim that no future retry can ever occur. SwiftUI may coalesce the forty requested layout updates; this does not claim forty measured body evaluations or frames. No synthetic perpetual-deferred callback, delay-based readiness fix or automatic operation was added.

A second mounted-view case holds the old native shutdown across Library →Left behind →Library →Left behind →Library. The intermediate preparing task is cancelled before its source opens. The catalogue snapshot/listing identity remains available; retired omitted-path diagnostics clear, the retired stream rejects further invalidations, and the final page receives its own new change event. Exactly two sources open, after the old one drains. This is actual SwiftUI task-key/cancellation wiring with controlled feeds, not live pointer/keyboard navigation.

The focused mounted-view cases passed on the existing implementation. That is evidence against this suspected loop in the exercised foreground/idle sequence, so the readiness publisher remains unchanged. A different sequence would need its own reproduction. This test does not establish live-window focus, scrolling, animation smoothness, helper network timing, process RSS or frame rate. It does not settle the earlier unexplained 0.8.41 execution refusal.

## Final verification

Test sources `9ff5a87`, branch `feat/native-workspace`. The complete final native run passed **426 XCTest +230 Swift Testing =656 tests**, with the one existing real-helper scenario gated out. Both new mounted-view cases passed within that full run. Product sources are unchanged from `c94b500`; no package was rebuilt and the current comparison app remains **Prepared 0.8.45 /291**. The exact-helper Trash/Undo and source ownership evidence from the [previous pass](native-app-watch-lifetime.md) remains separately scoped; Go/web/race and real-helper checks were not repeated for test/documentation-only changes.

After all owned jobs exited, **793,169,920 allocated artifact bytes (about 756 MiB)** were removed from the identity-checked verification build root. This is artifact `st_blocks`, not a guaranteed physical APFS free-space delta. Candidate/QA/normal signatures and bytes, the closed QA state, fixture installer bytes and original normal/Preview/installed-service process identities were verified after cleanup. Existing comparison apps and unrelated `.agents`/`semantic-review` directories remain. No live-window attempt was repeated against the unchanged native pipe failure.

[Exact test, preservation and cleanup evidence](native-app-library-readiness.json). The broader UI, feature coverage, native performance and distribution goal remains active.
