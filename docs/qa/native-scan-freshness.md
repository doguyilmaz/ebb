# Native incremental scan freshness — 0.8.12 /258

Date: 2026-11-14. Same `feat/native-workspace` checkout; no worktrees. This wave improves the reproduced immediate-rescan case and removes an inaccurate UI promise. It does not certify globally ordered FSEvents delivery or close the broad native quality goal.

## Reproduction and change

An independent test creates a folder/file immediately after a full baseline, then requests an incremental scan. The previous implementation missed the folder in **6 of 30** cases. Trace callbacks showed the omitted folder arriving after the update had already completed. A guessed quiet interval was not evidence that the change set was current.

| Before | After | Purpose |
| --- | --- | --- |
| A 30–250 ms quiet-period heuristic acknowledges the change set | Observe an exact private marker through the native stream and consume its batch before acknowledging | Improve immediate rescans without guessing that silence means completion |
| Flush acknowledgement cannot carry cancellation/failure | Context-bound request and explicit result; unconfirmed requests fully scan | Retain accurate fallback and avoid indefinite waiting |
| File events are absent and watched-root changes are not requested | Native FileEvents and WatchRoot flags; leaf events map back to containing folders | Preserve directory-level update efficiency and detect replaced roots |
| A one-shot watcher is cancelled without awaiting cleanup | Await its owned goroutine/native stop before returning | Finish callback-handle and private-directory cleanup deterministically |
| “Your previous scan is still current” follows an unchanged journal result | “No changes reported” explains the result and directs a complete read to Scan | Describe the actual operation honestly |

The marker is one byte in a unique private directory under ebb's state, removed after the request. The selected folder receives no writes. The stream uses 100 ms latency; no sleep/quiet-window retry was added. Same-volume checks guard marker ordering assumptions. A cross-volume request remains unconfirmed and falls back to enumeration while advisory watching continues. A physical secondary-volume workload was not available in this pass.

The C bridge borrows native callback arrays only until Go copies the batch, removing two intermediate C allocations. Native stop still runs before the cgo handle is released. This is an ownership change, not a universal zero-leak claim.

## Platform limit

FSEvents remains advisory. Apple's guide describes rescanning changed subdirectories and keeping full-sweep behavior available. Watchman's current primary documentation records events arriving after synchronization cookies and flush completion under load, so a marker is **not a proof that every preceding change has arrived**. The marker addresses the observed race and improves synchronization; a globally current filesystem snapshot is not claimed. [Apple's FSEvents guide](https://developer.apple.com/library/archive/documentation/Darwin/Conceptual/FSEvents_ProgGuide/UsingtheFSEventsFramework/UsingtheFSEventsFramework.html), [Watchman's macOS synchronization limitation](https://facebook.github.io/watchman/docs/cookies.html).

Primary native Scan still requests full enumeration. The explicit quick check keeps its feature and reports folders that macOS identified. Execution-time identity/protection checks stay in place. Reliable stronger synchronization under hostile filesystem load remains an open architectural requirement; no privileged extension or additional user permission was introduced.

## Evidence

- Full Go suite: **469 top-level tests passed**, three skipped, 29 packages passed. Subtests are not counted again.
- Race run across fsevents, walk, app and server: **195 top-level tests passed**, two skipped. After the final one-shot lifetime change, the three changed packages passed **166** top-level tests under race, one skipped; these overlap and are not summed.
- Native suite: **178 XCTest cases + 12 Swift Testing functions passed**. Native component render also passed with the final test canvas.
- Both exact final packaged integration and handoff smoke flows passed. Strict candidate and private QA-copy signatures passed. Final helper SHA-256: `5a0163688809100a829a67635b956b117eb7b960b157a947c48892be04c0cc3f`.

Regressions include 30 cold and 30 live immediate creations, asserting that success remains incremental; fresh small-file review eligibility; content growth without directory timestamp changes; rename/delete; a reloaded engine; a replaced watched root requiring enumeration; 2,400 file-content changes checked against a full scan; read-only selected folders; marker privacy; cancellation followed by a successful request; marker-directory removal on normal stop; existing recovery/drop and snapshot-publication behavior.

An intermediate packaged comparison saw the old 0.8.11 helper miss **2 of 25** immediate creations and the intermediate candidate miss none. In the final comparison, both old and final helpers passed **25 of 25**. The old failure is intermittent; its passing repeat is retained. Every final candidate sample remained incremental and left no one-shot marker directory. Median wall observations were 94.399 ms for the old helper and 107.373 ms for the final helper; p95 was 231.392/276.800 ms. These sequential warm private fixtures ran alongside other local work and are **not a speedup claim or a controlled throughput benchmark**. Raw rounds, binaries and limits are in [the evidence record](native-scan-freshness.json).

## Visual validation and remaining live QA

The final ScanDetails component was rendered in a native NSHostingView with matching Aqua/Dark Aqua window appearance and an opaque native background. A long location path, explanation and action fit the actual 360-point width without clipping, at 326 points high. [Light render](native-scan-freshness-light.png), [dark render](native-scan-freshness-dark.png).

**Live window QA did not run.** Computer use returned `Sky Computer Use native pipe startup failed`; inventory and a fresh-session retry also failed. No shell UI automation was substituted. These component renders and packaged engine checks do not prove real toolbar/popover interaction. Re-run primary Scan, Check for changes, unchanged/changed summaries and normal quit in the private QA window when the host connection returns.

The private GUI fixture was verified and removed without ever being scanned. Original QA installer bytes, installed legacy app and comparison packages remain unchanged. Owned build/baseline intermediates are removed after jobs end; allocation is recorded in the JSON evidence. Web source did not change and its broad suite was not needlessly rerun. Review-popover transitions, detail-sheet sizing, cache budgets and broader native product/functional coverage remain active.
