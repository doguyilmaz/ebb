# Native live-event ownership and recovery — 0.8.34 /280

This wave starts from `e2d60f2` on `feat/native-workspace`, in the same checkout. Final checks passed **308 XCTest +213 Swift Testing =521 functions**, **29 Go packages**, `go vet ./...`, **80 web tests /274 expectations**, TypeScript checking and four focused Go race tests. The prepared package passed strict deep signature verification and three exact-helper integration probes. The broader native-product goal remains open.

## Reproduced source paths

The native client used an unbounded `AsyncThrowingStream`. Its producer could continue accepting decoded events while the consumer awaited a page/status/review read. The existing 1 MiB limit applied to a single wire line; multiple data lines could make a larger retained event. These are demonstrated queue/parser properties, not a claim that they caused every reported visible stutter.

The server's 32-slot subscriber channel silently dropped a new event when full, including completion or review-change notifications. The regression fixture fills that exact capacity and checks both old behavior and the new opted-in behavior. A slow subscriber remains independent of an actively reading subscriber. The app-wide Store is intentionally retained for menu-bar/background work; closing a window is not treated as a Store leak.

## Native stream

The Swift return type is now an owned, single-pass `EbbEventStream`; existing `for try await` callers continue to compile. Its immutable stream/iterator owners retain one producer task and an actor queue. Releasing an unconsumed stream, releasing its iterator while the stream is still retained, or cancelling a waiting consumer cancels the owned request and wakes the queue. Releasing a stream while its producer waits for capacity also releases that producer. Controlled URLProtocol/ephemeral-URLSession tests observe `stopLoading`; the real packaged integration still receives authenticated `hello` through URLSession. These are scoped request-lifetime checks, not proof of whole-app leak freedom.

The decoded queue holds at most **64 entries and 2 MiB of event name/payload bytes**. One producer-suspended event may additionally be retained outside that queue. The parser bounds each decoded event name plus joined payload to **1 MiB** and retains a single Data payload rather than a growing array of data-line strings; the wire-line limit remains 1 MiB. Foundation transport buffers, a consumer's current event and the rest of the process are outside the queue's byte accounting. No global RSS bound is claimed.

Only pending `scan.progress`, `duplicates.progress` and `plan.progress` UI states may coalesce, and only within the trailing progress segment. A completion/change/unknown event is a boundary: progress before it cannot be replaced by progress from after it. A 15,000-progress fixture leaves three latest states, followed by the exact completion/new-scan order. Received control events keep their order; if count/bytes are full, the producer waits instead of silently dropping them. The native UI already consumes the latest per-operation progress; named execution results, per-file receipts and saved history remain authoritative and unchanged.

## Explicit recovery, native and web

New clients request `resync=1`. Only these opted-in server subscriptions replace an overflowing stale backlog with `sync.required`. Repeated overflow retains a recovery marker; subsequent control events follow it. Legacy subscribers retain their prior behavior. Subscription registration now precedes the initial hello write. The new event is additive in the generated web contract; header authentication and the browser's single-use ticket remain in place.

A marker is a request to reread state, **not a replay of every lost event**. Native clears stale progress, invalidates cached page reads, refreshes status/reviews, and reloads the visible page. Duplicate state is explicitly read even if its missed notification was a start and the local state still says idle. That requirement propagates through a coalesced refresh. Fixtures cover both missed-start and missed-finish states, refreshed Apps/receipt pages and review reads without mutation. A held old response or marker from a retired client cannot replace a newer connection.

Web invalidates the affected result, operation-receipt and pending-review queries and clears stale scan progress. A replacement hello also requests a refresh. Native performs the same resync when a later connection attempt receives hello. Initial hello does not duplicate the normal startup reads. In the browser client, callbacks from closed/replaced EventSources are ignored; repeated errors from an old source cannot schedule more reconnects or close its replacement. Existing retry delays are retained.

## UI/UX review

| Before | After | Why |
| --- | --- | --- |
| A busy consumer could replay a growing queue of obsolete progress | Latest pending transient states within explicit control boundaries | Reduce obsolete UI work while preserving result/change ordering |
| A full server channel silently lost the notification | Opted-in overflow marker followed by authoritative refresh | Make a gap recoverable instead of leaving a silently stale workspace |
| Recovery relied on the old local duplicate-running flag | A resync requests duplicate state unconditionally | Recover a missed start as well as a missed finish |
| Browser callbacks could arrive from an unsubscribed/replaced source | Every handler/error checks its source owner | Retired connections cannot change new live state or timers |
| The live-warning text cleared when a stream object was created | Clear it after an actual event is received | Avoid briefly presenting an unanswered connection as recovered |
| Stream/request cleanup depended on the continuation/task relationship | Explicit single-pass stream and iterator lifetime | Make request cancellation observable independently of a window's lifetime |

No page/feature was removed and this wave adds no layout or motion styling. Existing full-suite layout checks pass. No new screenshot set or live GUI run is claimed; the latest live-tool check from 279 failed with `Sky Computer Use native pipe startup failed` and `The browser access host is unavailable`. Pointer/keyboard/trackpad interaction, frame rate and perceived animation quality remain open.

## Evidence and practical limits

New checks comprise 14 Core XCTest functions, two native resync functions with multiple start/finish/page cases, four server tests and two additional web tests. Queue fixtures cover count and byte backpressure, cancellation while blocked, ordered control/error delivery and bounded progress. Parser fixtures cover joined-data limits, UTF-8/name bytes, empty data and immutable returned payloads; client fixtures cover HTTP errors and CRLF/EOF. Server race checks exercise concurrent publishing and subscriber retirement. Browser timers are captured and invoked only inside the test fixture; no production timing workaround was added.

Review after the first passing run expanded recovery from missed-finish to missed-start and added the forced duplicate read. Final native evidence is `ebb-native-280-swift-final2.log`; only whitespace formatting in its new test file followed that run. Existing publisher code was not changed; its thirteen fixture tests remain build 278 evidence. This wave exercised the actual staged publication path again.

The updated helper is required to emit overflow markers. The installed legacy 0.1.6 daemon was preserved and does not gain that behavior from a new frontend alone. Older helpers retain their existing polling/manual-refresh limitations. This protocol is not a durable event log and does not promise recovery of each intermediate progress/error notification. A failed authoritative read still reports its error; disconnected intervals before the first subscription and external/network/OS lifetimes are not certified. Queue accounting does not establish a full memory budget or security audit.

The prepared candidate is `dist/native-refined/Prepared/0.8.34-280/ebb Refined.app`. The ordinary target remains 0.8.31 /277 with its captured directory identity and five file hashes unchanged and PID 94172 still running; it was not quit/restarted and its in-memory build remains unverified. The isolated QA copy was updated while closed, with identity/environment and the installer fixture preserved, then verified without launch. Comparison Preview and the installed service remain untouched.

No real host cleanup, Homebrew operation, app quit, App Store action, service change or deployment was performed. Controlled fake transport/temporary fixtures and isolated packaged-helper tests were used. These are defensive reliability/resource fixes; no new completed whole-codebase security audit or cross-principal vulnerability claim is made.

[Exact checks, hashes and cleanup](native-live-events.json).

## Completed-artifact cleanup

After all owned jobs ended, **727.24 MiB allocated** of SwiftPM output and the job-specific Go race cache were removed. The cache root was verified to have been created during this job. Current/recent prepared packages, the running normal target, closed QA, comparison app, installed service and private installer remain. No worktree was created; global disk-space change is not wholly attributed to this cleanup.
